import Foundation
import os

/// Lists outdated Homebrew formula and cask versions; injected so tests never run `brew`.
public protocol HomebrewOldVersionsProviding: Sendable {
    /// Nil when Homebrew is not installed.
    func snapshot() async throws -> HomebrewOldVersionsSnapshot?
}

/// Runs the read-only `brew cleanup --dry-run` as the current user and sizes each old version on disk.
public struct LiveHomebrewOldVersionsProvider: HomebrewOldVersionsProviding {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "HomebrewOldVersions")
    /// A dry run takes a couple of seconds; give slow disks room but never hang a scan.
    public static let defaultTimeout: Duration = .seconds(120)

    private let runner: any HomebrewCommandRunning
    private let locate: @Sendable () -> HomebrewInstallation?
    private let timeout: Duration

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = LiveHomebrewOldVersionsProvider.defaultTimeout,
        locate: @escaping @Sendable () -> HomebrewInstallation? = { HomebrewInstallation.locate() }
    ) {
        self.runner = runner
        self.timeout = timeout
        self.locate = locate
    }

    public func snapshot() async throws -> HomebrewOldVersionsSnapshot? {
        guard let installation = locate() else {
            Self.logger.notice("Homebrew not found; skipping old versions")
            return nil
        }
        let result = try await runner.run(
            brewPath: installation.brewPath, arguments: ["cleanup", "--dry-run"], timeout: timeout
        )
        guard result.status == 0 else {
            throw HomebrewCleanupError.commandFailed(status: result.status, message: Self.lastLine(of: result.output))
        }
        let versions = HomebrewOldVersionsParser.parse(result.output, installation: installation)
        let items = try await Self.makeItems(HomebrewOldVersionsParser.grouped(versions), installation: installation)
        Self.logger.info("Homebrew has \(versions.count) old versions in \(items.count) packages")
        return HomebrewOldVersionsSnapshot(items: items)
    }

    // MARK: Helpers

    /// Measures folders off the caller's actor; one item per formula or cask.
    @concurrent
    private static func makeItems(
        _ groups: [[HomebrewOldVersion]], installation: HomebrewInstallation
    ) async throws -> [CleanupItem] {
        let inspector = CleanupFileInspector(fileManager: .default)
        return try groups.compactMap { versions in
            try Task.checkCancellation()
            return try makeItem(versions, installation: installation, inspector: inspector)
        }
    }

    private static func makeItem(
        _ versions: [HomebrewOldVersion], installation: HomebrewInstallation, inspector: CleanupFileInspector
    ) throws -> CleanupItem? {
        guard let first = versions.first else { return nil }
        let root = first.kind == .formula ? installation.cellar : installation.caskroom
        let size = try versions.reduce(Int64(0)) { total, version in
            let measured = try inspector.allocatedSize(of: version.versionFolder)
            return total + (measured > 0 ? measured : version.reportedBytes ?? 0)
        }
        guard size > 0 else { return nil }
        return CleanupItem(
            url: root.appendingPathComponent(first.name, isDirectory: true),
            category: .homebrewOldVersions,
            displayName: HomebrewOldVersionsParser.displayName(name: first.name, versionCount: versions.count),
            sizeInBytes: size,
            lastModified: versions.compactMap { inspector.modificationDate(of: $0.versionFolder) }.max()
        )
    }

    /// Last non-empty output line, used as a short failure reason.
    static func lastLine(of output: String) -> String {
        output.split(whereSeparator: \.isNewline).last.map(String.init) ?? ""
    }
}
