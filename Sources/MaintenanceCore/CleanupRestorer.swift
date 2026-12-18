import Foundation
import os

/// Why an item could not be put back.
public enum CleanupRestoreFailureReason: Sendable, Hashable {
    /// Deleted permanently, already put back, or not a file.
    case notRestorable
    /// The Trash was emptied or the item was moved out of it.
    case missingFromTrash
    /// Something already exists at the original location; it is never overwritten.
    case originalOccupied
    /// The original folder is gone and lies outside the home folder, so it isn't recreated.
    case parentMissing
    /// The move itself failed.
    case moveFailed(String)
}

public struct CleanupRestoreFailure: Sendable, Hashable {
    public let item: CleanupHistoryItem
    public let reason: CleanupRestoreFailureReason

    public init(item: CleanupHistoryItem, reason: CleanupRestoreFailureReason) {
        self.item = item
        self.reason = reason
    }
}

/// Outcome of a Put Back: the entry with restored items marked, and per-item results.
public struct CleanupRestoreReport: Sendable, Hashable {
    public let entry: CleanupHistoryEntry
    public let restored: [CleanupHistoryItem]
    public let failed: [CleanupRestoreFailure]

    public init(entry: CleanupHistoryEntry, restored: [CleanupHistoryItem], failed: [CleanupRestoreFailure]) {
        self.entry = entry
        self.restored = restored
        self.failed = failed
    }
}

/// Moves trashed cleanup items back where they were. Never overwrites anything.
public struct CleanupRestorer: @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "CleanupRestorer")

    private let fileManager: FileManager
    private let homePath: String

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) {
        self.homePath = homeDirectory.standardizedFileURL.path
        self.fileManager = fileManager
    }

    /// Puts back every restorable item of `entry`.
    public func putBack(_ entry: CleanupHistoryEntry) -> CleanupRestoreReport {
        putBack(Set(entry.restorableItems.map(\.id)), in: entry)
    }

    /// Puts back the items of `entry` whose ids are in `ids`.
    public func putBack(_ ids: Set<CleanupHistoryItem.ID>, in entry: CleanupHistoryEntry) -> CleanupRestoreReport {
        var restored: [CleanupHistoryItem] = []
        var failed: [CleanupRestoreFailure] = []
        for item in entry.items where ids.contains(item.id) {
            if let reason = restore(item) {
                failed.append(CleanupRestoreFailure(item: item, reason: reason))
            } else {
                restored.append(item)
            }
        }
        Self.logger.info("Put back \(restored.count) items, \(failed.count) failed")
        let updated = entry.markingRestored(Set(restored.map(\.id)))
        return CleanupRestoreReport(entry: updated, restored: restored, failed: failed)
    }

    // MARK: Helpers

    /// Moves one item back; returns why it failed, nil on success.
    private func restore(_ item: CleanupHistoryItem) -> CleanupRestoreFailureReason? {
        guard item.canPutBack, let trashedPath = item.trashedPath, isTrashPath(trashedPath) else { return .notRestorable }
        let original = URL(fileURLWithPath: item.originalPath).standardizedFileURL
        guard original.path == item.originalPath, original.path != "/" else { return .notRestorable }
        let trashed = URL(fileURLWithPath: trashedPath)
        guard exists(trashed) else { return .missingFromTrash }
        guard !exists(original) else { return .originalOccupied }
        do {
            guard try ensureParent(of: original) else { return .parentMissing }
            // `moveItem` fails rather than replace an existing item, so a race can't overwrite.
            try fileManager.moveItem(at: trashed, to: original)
            return nil
        } catch {
            Self.logger.error("Put back failed for \(item.originalPath, privacy: .private): \(error.localizedDescription, privacy: .public)")
            return .moveFailed(error.localizedDescription)
        }
    }

    /// Creates a missing parent folder, but only inside the home folder. False when it can't.
    private func ensureParent(of url: URL) throws -> Bool {
        let parent = url.deletingLastPathComponent()
        if exists(parent) { return true }
        guard parent.path.hasPrefix(homePath + "/") else { return false }
        try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        return true
    }

    /// Existence without following a symlink at the path itself.
    private func exists(_ url: URL) -> Bool {
        (try? fileManager.attributesOfItem(atPath: url.path)) != nil
    }

    /// Only paths inside a Trash folder are moved, so a damaged history can't move arbitrary files.
    private func isTrashPath(_ path: String) -> Bool {
        let components = URL(fileURLWithPath: path).standardizedFileURL.pathComponents
        return components.contains(".Trash") || components.contains(".Trashes")
    }
}
