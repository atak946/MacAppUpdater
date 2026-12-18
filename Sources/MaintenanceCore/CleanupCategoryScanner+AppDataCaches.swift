import Foundation

/// `.appDataCaches`: Chromium/Electron caches under `~/Library/Application Support`.
extension CleanupCategoryScanner {
    /// Running apps are read once here, per scan; their caches are left alone.
    func appDataCaches(
        runningAppNames: RunningApplicationNames.Provider = RunningApplicationNames.live
    ) throws -> [CleanupItem] {
        let scanner = self
        let minimumSize = configuration.minimumCacheSize
        return try AppDataCacheFinder(
            locations: locations,
            inspector: inspector,
            runningAppNames: runningAppNames()
        ) { url, name, owner in
            try scanner.makeItem(url, category: .appDataCaches, displayName: name, minimumSize: minimumSize, owner: owner)
        }.items()
    }
}
