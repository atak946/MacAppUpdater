import Foundation

extension CleanupLocations {
    /// Attachments Mail saved when they were opened (Quick Look, double-click).
    static let mailDownloads = "Library/Containers/com.apple.mail/Data/Library/Mail Downloads"
    /// Messages attachments. Needs Full Disk Access.
    static let messagesAttachments = "Library/Messages/Attachments"
}

// MARK: - Mail and Messages attachments

extension CleanupCategoryScanner {
    /// Messages attachments smaller than this are not offered.
    static let messageAttachmentMinimumSize: Int64 = 5 * CleanupScanConfiguration.megabyte
    /// Messages attachments modified more recently than this are not offered.
    static let messageAttachmentMinimumAge: TimeInterval = 365 * CleanupScanConfiguration.day
    /// Upper bound on entries visited under the Messages attachments folder.
    static let messageAttachmentMaximumVisitedEntries = 200_000
    /// How many visited entries between cancellation checks during the walk.
    private static let messageAttachmentCancellationInterval = 256

    private static let messageAttachmentKeys: [URLResourceKey] = [
        .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
    ]

    func messageAttachments() throws -> [CleanupItem] {
        try mailDownloads() + messagesAttachments()
    }

    /// Each entry of Mail Downloads: "Mail — invoice.pdf".
    private func mailDownloads() throws -> [CleanupItem] {
        try inspector.children(of: locations.url(CleanupLocations.mailDownloads)).compactMap { url in
            try Task.checkCancellation()
            return try makeItem(url, category: .messageAttachments, displayName: "Mail — \(mailDownloadName(url))")
        }
    }

    /// Mail keeps each download in its own UUID folder; show the file inside when there is just one.
    private func mailDownloadName(_ url: URL) -> String {
        guard inspector.isDirectory(url) else { return url.lastPathComponent }
        let contents = inspector.children(of: url)
        return contents.count == 1 ? contents[0].lastPathComponent : url.lastPathComponent
    }

    /// Large, old files under Messages attachments, one item per file: "Messages — IMG_1234.HEIC".
    private func messagesAttachments() throws -> [CleanupItem] {
        let root = locations.url(CleanupLocations.messagesAttachments)
        guard let enumerator = inspector.fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: Self.messageAttachmentKeys,
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in true }
        ) else { return [] }
        let cutoff = now.addingTimeInterval(-Self.messageAttachmentMinimumAge)
        var items: [CleanupItem] = []
        var visited = 0
        while let url = enumerator.nextObject() as? URL {
            visited += 1
            if visited % Self.messageAttachmentCancellationInterval == 0 { try Task.checkCancellation() }
            if visited > Self.messageAttachmentMaximumVisitedEntries { break }
            if let item = try messagesAttachment(url, cutoff: cutoff) { items.append(item) }
        }
        return items
    }

    private func messagesAttachment(_ url: URL, cutoff: Date) throws -> CleanupItem? {
        guard let values = try? url.resourceValues(forKeys: Set(Self.messageAttachmentKeys)),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let modified = values.contentModificationDate, modified < cutoff else { return nil }
        let size = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        guard size >= Self.messageAttachmentMinimumSize else { return nil }
        let item = try makeItem(
            url, category: .messageAttachments,
            displayName: "Messages — \(url.lastPathComponent)",
            minimumSize: Self.messageAttachmentMinimumSize
        )
        return item?.withLastModified(modified)
    }
}
