import AppUpdaterCore
import Foundation
import os

/// Removes old formula and cask versions with `brew cleanup -- <name>`, one package at a time.
/// Homebrew decides which versions go (never the linked or newest one); the folders are outside
/// the home folder, so they are never moved to the Trash.
public struct HomebrewOldVersionsCleaner: CleanupPerforming {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "HomebrewOldVersionsCleaner")
    /// Removing a large keg can take a while; a hung brew must not block the whole cleanup.
    public static let defaultTimeout: Duration = .seconds(300)

    private let runner: any HomebrewCommandRunning
    private let locate: @Sendable () -> HomebrewInstallation?
    private let timeout: Duration

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = HomebrewOldVersionsCleaner.defaultTimeout,
        locate: @escaping @Sendable () -> HomebrewInstallation? = { HomebrewInstallation.locate() }
    ) {
        self.runner = runner
        self.timeout = timeout
        self.locate = locate
    }

    // MARK: CleanupPerforming

    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    public func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        let installation = locate()
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        for item in items {
            do {
                try await clean(item, installation: installation)
                removed.append(item)
                progress(item, true)
            } catch {
                progress(item, false)
                let reason = Self.reason(for: error)
                Self.logger.error("brew cleanup failed for \(item.url.lastPathComponent, privacy: .public): \(reason, privacy: .public)")
                failed.append(CleanupFailure(item: item, reason: reason))
            }
        }
        Self.logger.info("Homebrew cleanup removed \(removed.count) packages' old versions, \(failed.count) failed")
        return CleanupResult(removed: removed, failed: failed)
    }

    // MARK: Helpers

    private func clean(_ item: CleanupItem, installation: HomebrewInstallation?) async throws {
        guard let installation else { throw HomebrewCleanupError.notInstalled }
        let name = try Self.packageName(of: item, installation: installation)
        // "--" ends option parsing; the name is its own argv entry (no shell, never sudo).
        let result = try await runner.run(
            brewPath: installation.brewPath, arguments: ["cleanup", "--", name], timeout: timeout
        )
        guard result.status == 0 else {
            throw HomebrewCleanupError.commandFailed(
                status: result.status, message: LiveHomebrewOldVersionsProvider.lastLine(of: result.output)
            )
        }
    }

    /// The package name, only for an item that is exactly `<prefix>/Cellar/<name>` or `<prefix>/Caskroom/<name>`.
    static func packageName(of item: CleanupItem, installation: HomebrewInstallation) throws -> String {
        guard item.category == .homebrewOldVersions else { throw HomebrewCleanupError.notAnOldVersionsFolder }
        let folder = item.url.standardizedFileURL
        let parent = folder.deletingLastPathComponent().standardizedFileURL.path
        guard parent == installation.cellar.path || parent == installation.caskroom.path else {
            throw HomebrewCleanupError.notAnOldVersionsFolder
        }
        let name = folder.lastPathComponent
        guard !name.contains("/"), !name.hasPrefix("-"), HomebrewCLI.isValidFormulaName(name) else {
            throw HomebrewCleanupError.invalidName(name)
        }
        return name
    }

    private static func reason(for error: any Error) -> String {
        if error is CancellationError { return "Cleanup was cancelled" }
        return error.localizedDescription
    }
}
