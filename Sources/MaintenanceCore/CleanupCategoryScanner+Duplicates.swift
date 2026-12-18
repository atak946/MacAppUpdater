import Foundation

// MARK: - Duplicate files

extension CleanupCategoryScanner {
    /// Identical copies of files under home. In each set of identical files the oldest
    /// (by creation date, then shortest path) is kept and never offered; every other copy is
    /// an item sized by what trashing it actually frees: APFS clones and hard links free nothing.
    func duplicates() throws -> [CleanupItem] {
        let walker = DuplicateFileWalker(
            home: locations.home, library: locations.library, trash: locations.trash,
            inspector: inspector
        )
        let grouper = DuplicateGrouper(
            hasher: FileContentHasher(), fullHashBudget: DuplicateGrouper.defaultFullHashBudget
        )
        let groups = try grouper.identicalGroups(try walker.candidates())
        return try groups.flatMap { group in
            try Task.checkCancellation()
            return duplicateItems(in: group)
        }
    }

    /// Items for every copy in `group` except the kept one.
    private func duplicateItems(in group: [DuplicateCandidate]) -> [CleanupItem] {
        guard let kept = Self.copyToKeep(in: group) else { return [] }
        let keptLabel = Self.homeRelativePath(of: kept.url, home: locations.home)
        return group
            .filter { $0.identity != kept.identity }
            .compactMap { duplicateItem($0, keptLabel: keptLabel) }
    }

    private func duplicateItem(_ copy: DuplicateCandidate, keptLabel: String) -> CleanupItem? {
        // Another hard link to this file would keep its blocks alive.
        guard copy.linkCount <= 1, copy.url.cleanupIsStrictlyInside(locations.home) else { return nil }
        let reclaimable = APFSPrivateSize.of(copy.url) ?? copy.allocatedSize
        guard reclaimable > 0 else { return nil }
        return CleanupItem(
            url: copy.url,
            category: .duplicates,
            displayName: "\(copy.url.lastPathComponent) — copy of \(keptLabel)",
            sizeInBytes: reclaimable,
            lastAccessed: copy.accessed ?? copy.modified,
            lastModified: copy.modified
        )
    }

    /// The oldest copy by creation date; ties (or missing dates) go to the shortest path.
    static func copyToKeep(in group: [DuplicateCandidate]) -> DuplicateCandidate? {
        group.min { lhs, rhs in
            let left = lhs.created ?? .distantFuture
            let right = rhs.created ?? .distantFuture
            if left != right { return left < right }
            let leftPath = lhs.url.path
            let rightPath = rhs.url.path
            if leftPath.count != rightPath.count { return leftPath.count < rightPath.count }
            return leftPath < rightPath
        }
    }

    /// `~/Documents/a.mov` for a file under home; the full path otherwise.
    static func homeRelativePath(of url: URL, home: URL) -> String {
        let homePath = home.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        let prefix = homePath.hasSuffix("/") ? homePath : homePath + "/"
        guard path.hasPrefix(prefix) else { return path }
        return "~/" + String(path.dropFirst(prefix.count))
    }
}
