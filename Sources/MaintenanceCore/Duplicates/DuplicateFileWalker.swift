import Foundation

/// Walks home for regular files big enough to be worth deduplicating.
/// Never follows symlinks, never enters packages, hidden folders, `~/Library`, the Trash,
/// git internals or build/dependency folders. Bounded by depth and visited-entry limits.
struct DuplicateFileWalker: Sendable {
    // MARK: Constants

    /// Smallest file considered.
    static let minimumFileSize: Int64 = CleanupScanConfiguration.megabyte
    /// Deepest folder level entered below home.
    static let maximumDepth = 12
    /// Entries visited before the walk stops.
    static let maximumVisitedEntries = 250_000
    /// Visited entries between cancellation checks.
    private static let cancellationInterval = 256
    /// Folder names never entered.
    private static let skippedFolderNames: Set<String> = [
        ".git", ".svn", ".hg", "node_modules", ".build", "target", "Pods", "DerivedData", ".Trash",
    ]
    /// Folder extensions treated as bundles even when Launch Services does not flag them as packages.
    private static let bundleExtensions: Set<String> = [
        "app", "bundle", "framework", "xcarchive", "photoslibrary", "xcodeproj", "xcworkspace",
        "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle", "logicx", "band", "plugin", "kext",
    ]
    static let resourceKeys: [URLResourceKey] = [
        .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .fileSizeKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .creationDateKey,
        .contentModificationDateKey, .contentAccessDateKey,
    ]

    let home: URL
    let library: URL
    let trash: URL
    let inspector: CleanupFileInspector

    // MARK: Walk

    /// Every regular file of at least `minimumFileSize` bytes, in enumeration order.
    func candidates() throws -> [DuplicateCandidate] {
        guard let enumerator = inspector.fileManager.enumerator(
            at: home,
            includingPropertiesForKeys: Self.resourceKeys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return [] }
        let excluded = Set([library, trash].map { $0.resolvingSymlinksInPath().standardizedFileURL.path })
        let keys = Set(Self.resourceKeys)
        var found: [DuplicateCandidate] = []
        var visited = 0
        while let url = enumerator.nextObject() as? URL {
            visited += 1
            if visited % Self.cancellationInterval == 0 { try Task.checkCancellation() }
            if visited > Self.maximumVisitedEntries { break }
            guard let values = try? url.resourceValues(forKeys: keys), values.isSymbolicLink != true else { continue }
            if values.isDirectory == true {
                if shouldSkip(folder: url, values: values, excluded: excluded) || enumerator.level >= Self.maximumDepth {
                    enumerator.skipDescendants()
                }
                continue
            }
            if let candidate = candidate(url, values: values) { found.append(candidate) }
        }
        return found
    }

    private func shouldSkip(folder url: URL, values: URLResourceValues, excluded: Set<String>) -> Bool {
        if values.isPackage == true { return true }
        if Self.skippedFolderNames.contains(url.lastPathComponent) { return true }
        if Self.bundleExtensions.contains(url.pathExtension.lowercased()) { return true }
        return excluded.contains(url.resolvingSymlinksInPath().standardizedFileURL.path)
    }

    private func candidate(_ url: URL, values: URLResourceValues) -> DuplicateCandidate? {
        guard values.isRegularFile == true, values.isPackage != true,
              Int64(values.fileSize ?? 0) >= Self.minimumFileSize,
              url.cleanupIsStrictlyInside(home) else { return nil }
        return DuplicateCandidate.make(url: url, values: values)
    }
}
