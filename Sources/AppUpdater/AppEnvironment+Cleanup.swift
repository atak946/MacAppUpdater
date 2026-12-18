import Foundation
import MaintenanceCore

/// Builds the cleanup engine shared by the Cleanup screen and scheduled cleanup, so both scan the
/// same categories with the same thresholds.
enum CleanupEngineFactory {
    /// Thresholds edited under Settings › General › Cleanup Rules, read at every scan.
    static let thresholds = CleanupThresholdStore()

    /// Categories found by running a tool or reading Spotlight before the scan.
    static func prefetchers() -> [CleanupCategory: any CleanupPrefetching] {
        [
            .simulators: LiveSimulatorPrefetcher(),
            .rustToolchains: LiveRustToolchainPrefetcher(),
            .dockerData: LiveDockerDataPrefetcher(),
            .localSnapshots: LiveLocalSnapshotPrefetcher(),
            .unusedApps: UnusedAppsPrefetcher(),
            .oldXcodeVersions: OldXcodeVersionsPrefetcher(),
        ]
    }

    static func makeScanner() -> FileSystemCleanupScanner {
        let thresholds = thresholds
        return FileSystemCleanupScanner(
            configurationProvider: { thresholds.configuration() },
            installedApps: LiveInstalledAppCatalog(),
            homebrew: LiveHomebrewOldVersionsProvider(),
            prefetchers: prefetchers(),
            systemLibrary: URL(fileURLWithPath: "/Library", isDirectory: true)
        )
    }

    /// Trash for files in home; the owning tool or the uninstaller for everything else.
    static func makeCleaner() -> RoutingCleanupPerformer {
        let apps = AppBundleCleaner()
        return RoutingCleanupPerformer(inner: TrashCleaner(), routes: [
            .simulators: SimulatorCleaner(),
            .rustToolchains: RustToolchainCleaner(),
            .dockerData: DockerDataCleaner(),
            .localSnapshots: LocalSnapshotCleaner(),
            .unusedApps: apps,
            .oldXcodeVersions: apps,
        ])
    }
}
