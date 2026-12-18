import Foundation
import os

/// Performs the actual removal of a file or folder. Injected so tests never touch the real Trash.
public protocol CleanupItemRemoving: Sendable {
    /// Moves `url` to the user's Trash (recoverable) and returns where it now lives, when known.
    @discardableResult func moveToTrash(_ url: URL) throws -> URL?
    /// Deletes `url` permanently.
    func removePermanently(_ url: URL) throws
}

/// `FileManager`-backed remover used in production.
public struct FileManagerItemRemover: CleanupItemRemoving, @unchecked Sendable {
    private let fileManager: FileManager

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    @discardableResult public func moveToTrash(_ url: URL) throws -> URL? {
        var resulting: NSURL?
        try fileManager.trashItem(at: url, resultingItemURL: &resulting)
        return resulting as URL?
    }

    public func removePermanently(_ url: URL) throws {
        try fileManager.removeItem(at: url)
    }
}

/// Moves cleanup items to the Trash; items of the `.trash` category are deleted permanently.
public struct TrashCleaner: CleanupPerforming {
    // MARK: Dependencies

    private static let logger = Logger(subsystem: "com.macappupdater", category: "TrashCleaner")

    private let pathGuard: CleanupPathGuard
    private let remover: any CleanupItemRemoving

    /// Creates a cleaner. Defaults operate on the current user's home with `FileManager`.
    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        remover: any CleanupItemRemoving = FileManagerItemRemover()
    ) {
        self.pathGuard = CleanupPathGuard(home: homeDirectory)
        self.remover = remover
    }

    // MARK: CleanupPerforming

    /// Removes each item independently, collecting failures instead of stopping.
    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    public func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        var trashedLocations: [CleanupItem.ID: URL] = [:]
        for item in items {
            do {
                if let trashedURL = try remove(item) { trashedLocations[item.id] = trashedURL }
                removed.append(item)
                progress(item, true)
            } catch {
                progress(item, false)
                Self.logger.error("Cleanup failed for \(item.url.path, privacy: .private): \(error.localizedDescription, privacy: .public)")
                failed.append(CleanupFailure(item: item, reason: error.localizedDescription))
            }
        }
        Self.logger.info("Cleanup removed \(removed.count) items, \(failed.count) failed")
        return CleanupResult(removed: removed, failed: failed, trashedLocations: trashedLocations)
    }

    // MARK: Helpers

    /// Removes `item`; returns its new location in the Trash, nil when deleted for good.
    private func remove(_ item: CleanupItem) throws -> URL? {
        if item.category == .trash {
            try pathGuard.validatePermanentDeletion(item.url)
            try remover.removePermanently(item.url)
            return nil
        }
        try pathGuard.validate(item.url)
        return try remover.moveToTrash(item.url)
    }
}
