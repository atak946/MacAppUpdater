import Foundation
import os

/// One item of a past cleanup: where it was, where it went and whether it was put back.
public struct CleanupHistoryItem: Codable, Sendable, Hashable, Identifiable {
    public var id: String { originalPath }
    /// File path for files; the full URL string for non-file items (e.g. Docker images).
    public let originalPath: String
    /// Where the item lives in the Trash; nil when it was deleted permanently.
    public let trashedPath: String?
    public let category: CleanupCategory
    public let sizeInBytes: Int64
    public let displayName: String
    public let isRestored: Bool

    public init(
        originalPath: String, trashedPath: String?, category: CleanupCategory,
        sizeInBytes: Int64, displayName: String, isRestored: Bool = false
    ) {
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.category = category
        self.sizeInBytes = sizeInBytes
        self.displayName = displayName
        self.isRestored = isRestored
    }

    /// Whether Put Back can be attempted: moved to the Trash (not deleted) and not restored yet.
    public var canPutBack: Bool { trashedPath != nil && !isRestored && originalPath.hasPrefix("/") }

    /// A copy marked as put back.
    public func markedRestored() -> CleanupHistoryItem {
        CleanupHistoryItem(
            originalPath: originalPath, trashedPath: trashedPath, category: category,
            sizeInBytes: sizeInBytes, displayName: displayName, isRestored: true
        )
    }
}

/// One finished cleanup run.
public struct CleanupHistoryEntry: Codable, Sendable, Hashable, Identifiable {
    public let id: UUID
    public let date: Date
    public let reclaimedBytes: Int64
    /// Bytes per category, keyed by `CleanupCategory.rawValue` (plain string keys keep the JSON readable).
    public let bytesByCategory: [String: Int64]
    public let items: [CleanupHistoryItem]

    public init(id: UUID = UUID(), date: Date, reclaimedBytes: Int64, bytesByCategory: [String: Int64], items: [CleanupHistoryItem]) {
        self.id = id
        self.date = date
        self.reclaimedBytes = reclaimedBytes
        self.bytesByCategory = bytesByCategory
        self.items = items
    }

    /// Builds an entry from a clean's result; nil when nothing was removed.
    public init?(result: CleanupResult, date: Date = Date()) {
        guard !result.removed.isEmpty else { return nil }
        let items = result.removed.map { item in
            CleanupHistoryItem(
                originalPath: item.url.isFileURL ? item.url.path : item.url.absoluteString,
                trashedPath: result.trashedLocations[item.id]?.path,
                category: item.category,
                sizeInBytes: item.sizeInBytes,
                displayName: item.displayName
            )
        }
        let bytes = Dictionary(result.removed.map { ($0.category.rawValue, $0.sizeInBytes) }, uniquingKeysWith: +)
        self.init(date: date, reclaimedBytes: result.reclaimedBytes, bytesByCategory: bytes, items: items)
    }

    /// Categories present in the entry, largest first; unknown raw values (newer versions) are skipped.
    public var categories: [CleanupCategory] {
        bytesByCategory.sorted { $0.value > $1.value }.compactMap { CleanupCategory(rawValue: $0.key) }
    }

    public var restorableItems: [CleanupHistoryItem] { items.filter(\.canPutBack) }
    public var canPutBack: Bool { items.contains(where: \.canPutBack) }

    /// A copy with the given items marked as put back.
    public func markingRestored(_ ids: Set<CleanupHistoryItem.ID>) -> CleanupHistoryEntry {
        CleanupHistoryEntry(
            id: id, date: date, reclaimedBytes: reclaimedBytes, bytesByCategory: bytesByCategory,
            items: items.map { ids.contains($0.id) ? $0.markedRestored() : $0 }
        )
    }
}

/// Pure list operations on the history, newest first.
public enum CleanupHistory {
    public static let defaultLimit = 100

    /// Adds `entry` at the front and drops the oldest beyond `limit`.
    public static func recording(_ entry: CleanupHistoryEntry, into entries: [CleanupHistoryEntry], limit: Int = defaultLimit) -> [CleanupHistoryEntry] {
        Array(([entry] + entries.filter { $0.id != entry.id }).prefix(max(limit, 0)))
    }

    /// Replaces the entry with the same id; unchanged when it isn't there.
    public static func replacing(_ entry: CleanupHistoryEntry, in entries: [CleanupHistoryEntry]) -> [CleanupHistoryEntry] {
        entries.map { $0.id == entry.id ? entry : $0 }
    }

    /// `~/Library/Application Support/MacAppUpdater/CleanupHistory.json`.
    public static var defaultFileURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support")
        return support.appending(path: "MacAppUpdater/CleanupHistory.json")
    }
}

/// Keeps the cleanup history as JSON on disk. Errors are logged, never thrown to the UI.
public actor CleanupHistoryStore {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "CleanupHistory")

    private let fileURL: URL
    private let limit: Int
    private var cached: [CleanupHistoryEntry]?

    public init(fileURL: URL = CleanupHistory.defaultFileURL, limit: Int = CleanupHistory.defaultLimit) {
        self.fileURL = fileURL
        self.limit = limit
    }

    /// All entries, newest first.
    public func entries() -> [CleanupHistoryEntry] {
        if let cached { return cached }
        let loaded = load()
        cached = loaded
        return loaded
    }

    /// Adds an entry and saves; returns the new list.
    @discardableResult
    public func record(_ entry: CleanupHistoryEntry) -> [CleanupHistoryEntry] {
        commit(CleanupHistory.recording(entry, into: entries(), limit: limit))
    }

    /// Replaces an entry (e.g. after Put Back) and saves; returns the new list.
    @discardableResult
    public func update(_ entry: CleanupHistoryEntry) -> [CleanupHistoryEntry] {
        commit(CleanupHistory.replacing(entry, in: entries()))
    }

    // MARK: Disk

    private func commit(_ entries: [CleanupHistoryEntry]) -> [CleanupHistoryEntry] {
        cached = entries
        save(entries)
        return entries
    }

    private func load() -> [CleanupHistoryEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([CleanupHistoryEntry].self, from: Data(contentsOf: fileURL))
        } catch {
            Self.logger.error("Couldn't read cleanup history: \(error.localizedDescription, privacy: .public)")
            // Keep the unreadable file aside so the next save doesn't silently replace it.
            let backup = fileURL.appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            return []
        }
    }

    private func save(_ entries: [CleanupHistoryEntry]) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(entries)
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.logger.error("Couldn't save cleanup history: \(error.localizedDescription, privacy: .public)")
        }
    }
}
