import Foundation

// MARK: - Developer project build output

extension CleanupCategoryScanner {
    /// Rebuildable build output (`node_modules`, `.build`, `target`, `bin`/`obj`, Gradle `build`/`.gradle`)
    /// in developer projects under home. See `ProjectArtifactFinder` for the rules.
    func projectArtifacts() throws -> [CleanupItem] {
        let scanner = self
        let minimumSize = configuration.minimumCacheSize
        return try ProjectArtifactFinder(
            home: locations.home,
            inspector: inspector,
            configuration: configuration,
            now: now,
            makeItem: { url, name in
                try scanner.makeItem(url, category: .projectArtifacts, displayName: name, minimumSize: minimumSize)
            }
        ).items()
    }
}
