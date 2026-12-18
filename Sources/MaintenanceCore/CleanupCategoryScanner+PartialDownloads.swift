import Foundation

/// `.partialDownloads`: unfinished browser downloads in `~/Downloads` (top level and one folder deep).
extension CleanupCategoryScanner {
    /// Extensions browsers give a download while it is in progress (`.download` is Safari's package).
    private static let partialDownloadExtensions: Set<String> = [
        "crdownload", "download", "part", "partial", "opdownload",
    ]
    /// aria2's control file; only counts when the data file it describes sits next to it.
    private static let aria2ControlExtension = "aria2"
    /// Downloads touched more recently than this may still be running.
    private static let partialDownloadMinimumAge: TimeInterval = 24 * 60 * 60

    func partialDownloads() throws -> [CleanupItem] {
        let cutoff = now.addingTimeInterval(-Self.partialDownloadMinimumAge)
        var items: [CleanupItem] = []
        for url in inspector.children(of: locations.downloads) {
            try Task.checkCancellation()
            if let item = try partialDownloadItem(url, cutoff: cutoff) {
                items.append(item)
            } else if isPlainFolder(url) {
                items += try inspector.children(of: url).compactMap { child in
                    try Task.checkCancellation()
                    return try partialDownloadItem(child, cutoff: cutoff)
                }
            }
        }
        return items
    }

    /// An item when `url` is an unfinished download last modified before `cutoff`.
    private func partialDownloadItem(_ url: URL, cutoff: Date) throws -> CleanupItem? {
        guard isPartialDownload(url),
              let modified = inspector.modificationDate(of: url), modified < cutoff else { return nil }
        return try makeItem(url, category: .partialDownloads)
    }

    private func isPartialDownload(_ url: URL) -> Bool {
        let fileExtension = url.pathExtension.lowercased()
        if Self.partialDownloadExtensions.contains(fileExtension) {
            // Safari's `.download` is a folder package; the others are plain files.
            return fileExtension == "download" ? inspector.isDirectory(url) : inspector.isRegularFile(url)
        }
        guard fileExtension == Self.aria2ControlExtension, inspector.isRegularFile(url) else { return false }
        let dataFile = url.deletingPathExtension()
        return inspector.fileManager.fileExists(atPath: dataFile.path)
    }

    /// A real folder (not a package such as an `.app`) worth looking into one level deep.
    private func isPlainFolder(_ url: URL) -> Bool {
        guard inspector.isDirectory(url) else { return false }
        return (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true
    }
}
