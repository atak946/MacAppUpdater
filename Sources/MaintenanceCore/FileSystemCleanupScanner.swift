import Foundation
import os

/// Scans the user's home for reclaimable space, one category at a time, off the main actor.
public struct FileSystemCleanupScanner: CleanupScanning, @unchecked Sendable {
    // MARK: Dependencies

    private static let logger = Logger(subsystem: "com.macappupdater", category: "CleanupScanner")

    private let homeDirectory: URL
    /// `/Library` in production, so broken system launchd jobs are found too; nil stays inside home.
    private let systemLibrary: URL?
    private let fileManager: FileManager
    private let configuration: @Sendable () -> CleanupScanConfiguration
    private let now: @Sendable () -> Date
    private let installedApps: (any InstalledAppCataloging)?
    private let homebrew: (any HomebrewOldVersionsProviding)?
    private let prefetchers: [CleanupCategory: any CleanupPrefetching]

    /// Creates a scanner. Defaults scan the current user's real home with production thresholds.
    /// Without `installedApps`, `.removedAppLeftovers` finds nothing: an unknown app list must never
    /// make everything look orphaned. Without `homebrew`, `.homebrewOldVersions` finds nothing.
    /// With `systemLibrary` (`/Library`), `.brokenLaunchAgents` also covers system launch agents and daemons.
    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default,
        configuration: CleanupScanConfiguration = CleanupScanConfiguration(),
        now: @escaping @Sendable () -> Date = { Date() },
        installedApps: (any InstalledAppCataloging)? = nil,
        homebrew: (any HomebrewOldVersionsProviding)? = nil,
        prefetchers: [CleanupCategory: any CleanupPrefetching] = [:],
        systemLibrary: URL? = nil
    ) {
        self.init(
            homeDirectory: homeDirectory, fileManager: fileManager, configurationProvider: { configuration },
            now: now, installedApps: installedApps, homebrew: homebrew, prefetchers: prefetchers,
            systemLibrary: systemLibrary
        )
    }

    /// Same as the other initializer, reading thresholds from `configurationProvider` at every scan
    /// (so settings changes apply without rebuilding the scanner).
    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default,
        configurationProvider: @escaping @Sendable () -> CleanupScanConfiguration,
        now: @escaping @Sendable () -> Date = { Date() },
        installedApps: (any InstalledAppCataloging)? = nil,
        homebrew: (any HomebrewOldVersionsProviding)? = nil,
        prefetchers: [CleanupCategory: any CleanupPrefetching] = [:],
        systemLibrary: URL? = nil
    ) {
        self.systemLibrary = systemLibrary
        self.homeDirectory = homeDirectory
        self.fileManager = fileManager
        self.configuration = configurationProvider
        self.prefetchers = prefetchers
        self.now = now
        self.installedApps = installedApps
        self.homebrew = homebrew
    }

    // MARK: CleanupScanning

    /// Scans `categories` in a stable order, reporting progress after each one.
    public func scan(
        categories: Set<CleanupCategory>,
        progress: @escaping @Sendable (CleanupScanProgress) -> Void
    ) async throws -> CleanupScanReport {
        let ordered = CleanupCategory.allCases.filter(categories.contains)
        var scanner = makeCategoryScanner()
        if categories.contains(.removedAppLeftovers) {
            scanner.removedApps = try await makeRemovedAppFinder(inspector: scanner.inspector)
        }
        if categories.contains(.homebrewOldVersions) {
            scanner.homebrewOldVersions = try await homebrewOldVersionsSnapshot()
        }
        scanner.prefetched = try await prefetchedItems(for: categories)
        var groups: [CleanupGroup] = []
        var seenPaths = Set<String>()
        for (index, category) in ordered.enumerated() {
            let found = try await Self.scanOffActor(category, with: scanner)
            let unique = found.filter { seenPaths.insert($0.url.cleanupCanonicalPath).inserted }
            let group = Self.makeGroup(category, items: unique)
            if let group { groups.append(group) }
            progress(CleanupScanProgress(
                category: category, fractionCompleted: Double(index + 1) / Double(ordered.count),
                foundBytes: group?.totalSize ?? 0, foundItems: group?.items.count ?? 0
            ))
        }
        let report = CleanupScanReport(groups: Self.sortedGroups(groups), scannedAt: now())
        Self.logger.info("Cleanup scan found \(report.totalSize, privacy: .public) bytes in \(groups.count) groups")
        return report
    }

    // MARK: Helpers

    /// Runs the prefetchers of the requested categories; a failing one only empties its category.
    private func prefetchedItems(for categories: Set<CleanupCategory>) async throws -> [CleanupCategory: [CleanupItem]] {
        var result: [CleanupCategory: [CleanupItem]] = [:]
        for (category, prefetcher) in prefetchers where categories.contains(category) {
            do {
                result[category] = try await prefetcher.items()
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                Self.logger.error("Skipping \(category.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return result
    }

    private func makeCategoryScanner() -> CleanupCategoryScanner {
        CleanupCategoryScanner(
            locations: CleanupLocations(home: homeDirectory, systemLibrary: systemLibrary),
            inspector: CleanupFileInspector(fileManager: fileManager),
            configuration: configuration(),
            now: now()
        )
    }

    /// Nil (category skipped) when there is no catalog, it fails, or it lists no installed app at all.
    private func makeRemovedAppFinder(inspector: CleanupFileInspector) async throws -> RemovedAppLeftoverFinder? {
        guard let installedApps else { return nil }
        let snapshot: InstalledAppSnapshot
        do {
            snapshot = try await installedApps.snapshot()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Self.logger.error("Skipping removed-app leftovers: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        guard !snapshot.installedBundleIdentifiers.isEmpty else {
            Self.logger.notice("Skipping removed-app leftovers: no installed apps found")
            return nil
        }
        return RemovedAppLeftoverFinder(home: homeDirectory, snapshot: snapshot, catalog: installedApps, inspector: inspector)
    }

    /// Nil (category empty) without a provider, without Homebrew, or when `brew` fails; only cancellation propagates.
    private func homebrewOldVersionsSnapshot() async throws -> HomebrewOldVersionsSnapshot? {
        guard let homebrew else { return nil }
        do {
            return try await homebrew.snapshot()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Self.logger.error("Skipping Homebrew old versions: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Runs the blocking file work on the concurrent executor, never on the caller's actor.
    @concurrent
    private static func scanOffActor(
        _ category: CleanupCategory,
        with scanner: CleanupCategoryScanner
    ) async throws -> [CleanupItem] {
        try Task.checkCancellation()
        let items = try scanner.items(for: category)
        try Task.checkCancellation()
        return items
    }

    /// A group with items sorted by size (largest first), or `nil` when empty.
    static func makeGroup(_ category: CleanupCategory, items: [CleanupItem]) -> CleanupGroup? {
        guard !items.isEmpty else { return nil }
        let sorted = items.sorted { lhs, rhs in
            lhs.sizeInBytes != rhs.sizeInBytes ? lhs.sizeInBytes > rhs.sizeInBytes : lhs.displayName < rhs.displayName
        }
        return CleanupGroup(category: category, items: sorted)
    }

    /// Groups ordered by total size, largest first.
    static func sortedGroups(_ groups: [CleanupGroup]) -> [CleanupGroup] {
        groups.sorted { $0.totalSize > $1.totalSize }
    }
}
