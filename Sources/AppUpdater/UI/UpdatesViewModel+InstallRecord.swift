import AppUpdaterCore
import Foundation

/// What the History page keeps about an install attempt beyond its outcome: the download size,
/// how long it took and whether release notes exist.
extension UpdatesViewModel {
    /// Highlights kept per entry ("What changed").
    private static let historyHighlightLimit = 3

    /// The history entry for `update`, filled from the download that just ran.
    func historyEntry(for update: AvailableUpdate, outcome: UpdateHistoryEntry.Outcome, now: Date = .now) -> UpdateHistoryEntry {
        UpdateHistoryEntry(
            update: update,
            outcome: outcome,
            date: now,
            downloadBytes: recordedDownloadBytes(for: update.id),
            duration: downloadStarts[update.id].map { max(0, now.timeIntervalSince($0)) },
            releaseHighlights: Self.inlineHighlights(update.releaseNotes)
        )
    }

    /// Stores the size of the file the downloader handed back.
    func rememberDownloadSize(of fileURL: URL, for id: AvailableUpdate.ID) {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            guard let size = (attributes[.size] as? NSNumber)?.int64Value, size > 0 else { return }
            downloadedBytes = downloadedBytes.merging([id: size]) { _, new in new }
        } catch {
            logger.notice("No size for download \(id, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The finished download's size, or what arrived before a failure (e.g. a checksum mismatch).
    private func recordedDownloadBytes(for id: AvailableUpdate.ID) -> Int64? {
        if let size = downloadedBytes[id] { return size }
        guard let received = downloadProgress[id]?.receivedBytes, received > 0 else { return nil }
        return received
    }

    /// The first points of notes shipped inside the feed; remote pages are not fetched here.
    private static func inlineHighlights(_ notes: ReleaseNotes?) -> [String]? {
        let content: ReleaseNotesContent
        switch notes {
        case .html(let html): content = .html(html, baseURL: nil)
        case .markdown(let markdown): content = .markdown(markdown)
        case .remote, nil: return nil
        }
        let highlights = ReleaseNotesSummary.highlights(from: content, limit: historyHighlightLimit)
        return highlights.isEmpty ? nil : highlights
    }
}
