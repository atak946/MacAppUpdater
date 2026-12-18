import Foundation
import Testing
@testable import MaintenanceCore

/// Remover that pretends to trash items into `<home>/.Trash/<name>` without touching the disk.
private final class LocatingRemover: CleanupItemRemoving, @unchecked Sendable {
    private let trashFolder: URL

    init(trashFolder: URL) {
        self.trashFolder = trashFolder
    }

    @discardableResult func moveToTrash(_ url: URL) throws -> URL? {
        trashFolder.appendingPathComponent(url.lastPathComponent)
    }

    func removePermanently(_ url: URL) throws {}
}

@Suite("Cleanup restore and history")
struct CleanupRestoreTests {
    private static let date = Date(timeIntervalSince1970: 1_800_000_000)

    private func item(_ url: URL, _ category: CleanupCategory = .userCaches) -> CleanupItem {
        CleanupItem(url: url, category: category, displayName: url.lastPathComponent, sizeInBytes: 100)
    }

    private func historyItem(original: URL, trashed: URL?, restored: Bool = false) -> CleanupHistoryItem {
        CleanupHistoryItem(
            originalPath: original.path, trashedPath: trashed?.path, category: .userCaches,
            sizeInBytes: 100, displayName: original.lastPathComponent, isRestored: restored
        )
    }

    private func makeEntry(_ items: [CleanupHistoryItem], date: Date = CleanupRestoreTests.date) -> CleanupHistoryEntry {
        CleanupHistoryEntry(
            date: date, reclaimedBytes: items.reduce(0) { $0 + $1.sizeInBytes },
            bytesByCategory: [CleanupCategory.userCaches.rawValue: items.reduce(0) { $0 + $1.sizeInBytes }], items: items
        )
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    // MARK: TrashCleaner

    @Test("trashed locations come from the remover; permanent deletions have none")
    func trashedLocations() async throws {
        let home = try FakeHome()
        let cache = try home.file("Library/Caches/com.example.App/x").deletingLastPathComponent()
        let trashItem = try home.file(".Trash/old.txt")
        let remover = LocatingRemover(trashFolder: home.url.appendingPathComponent(".Trash"))

        let result = await TrashCleaner(homeDirectory: home.url, remover: remover)
            .clean([item(cache), item(trashItem, .trash)])

        #expect(result.removed.count == 2)
        #expect(result.trashedLocations.count == 1)
        #expect(result.trashedLocations[cache.path] == home.url.appendingPathComponent(".Trash/com.example.App"))
        #expect(result.trashedLocations[trashItem.path] == nil)
    }

    @Test("a history entry built from a result keeps the trashed path per item")
    func entryFromResult() throws {
        let original = URL(fileURLWithPath: "/Users/someone/Library/Caches/a")
        let trashed = URL(fileURLWithPath: "/Users/someone/.Trash/a")
        let deleted = URL(fileURLWithPath: "/Users/someone/.Trash/b")
        let result = CleanupResult(
            removed: [item(original), item(deleted, .trash)], failed: [],
            trashedLocations: [original.path: trashed]
        )

        let entry = try #require(CleanupHistoryEntry(result: result, date: Self.date))

        #expect(entry.items.map(\.trashedPath) == [trashed.path, nil])
        #expect(entry.reclaimedBytes == 200)
        #expect(entry.restorableItems.map(\.originalPath) == [original.path])
        #expect(CleanupHistoryEntry(result: CleanupResult(removed: [], failed: [])) == nil)
    }

    // MARK: CleanupRestorer

    @Test("put back moves the file from the Trash to its original place and marks it restored")
    func putsBack() throws {
        let home = try FakeHome()
        let trashed = try home.file(".Trash/report.txt", bytes: 42)
        let original = home.url.appendingPathComponent("Documents/report.txt")
        try home.folder("Documents")
        let entry = makeEntry([historyItem(original: original, trashed: trashed)])

        let report = CleanupRestorer(homeDirectory: home.url).putBack(entry)

        #expect(report.failed.isEmpty)
        #expect(report.restored.map(\.originalPath) == [original.path])
        #expect(exists(original))
        #expect(!exists(trashed))
        #expect(report.entry.id == entry.id)
        #expect(report.entry.items.allSatisfy { $0.isRestored })
        #expect(!report.entry.canPutBack)
    }

    @Test("a missing parent folder inside home is recreated")
    func recreatesParentInsideHome() throws {
        let home = try FakeHome()
        let trashed = try home.file(".Trash/notes.txt")
        let original = home.url.appendingPathComponent("Projects/Old/notes.txt")

        let report = CleanupRestorer(homeDirectory: home.url).putBack(makeEntry([historyItem(original: original, trashed: trashed)]))

        #expect(report.failed.isEmpty)
        #expect(exists(original))
    }

    @Test("an occupied original path is never overwritten")
    func refusesOccupiedOriginal() throws {
        let home = try FakeHome()
        let trashed = try home.file(".Trash/report.txt", bytes: 10)
        let original = try home.file("Documents/report.txt", bytes: 99)
        let item = historyItem(original: original, trashed: trashed)

        let report = CleanupRestorer(homeDirectory: home.url).putBack(makeEntry([item]))

        #expect(report.restored.isEmpty)
        #expect(report.failed == [CleanupRestoreFailure(item: item, reason: .originalOccupied)])
        #expect(exists(trashed))
        #expect(try Data(contentsOf: original).count == 99)
        #expect(report.entry.items.first?.isRestored == false)
    }

    @Test("an item no longer in the Trash is reported missing")
    func reportsMissingFromTrash() throws {
        let home = try FakeHome()
        try home.folder(".Trash")
        let trashed = home.url.appendingPathComponent(".Trash/gone.txt")
        let original = home.url.appendingPathComponent("Documents/gone.txt")
        let item = historyItem(original: original, trashed: trashed)

        let report = CleanupRestorer(homeDirectory: home.url).putBack(makeEntry([item]))

        #expect(report.failed.map(\.reason) == [.missingFromTrash])
        #expect(!exists(original))
    }

    @Test("a trashed path outside a Trash folder is refused")
    func refusesNonTrashPath() throws {
        let home = try FakeHome()
        let elsewhere = try home.file("Library/stray.txt")
        let original = home.url.appendingPathComponent("Documents/stray.txt")
        let item = historyItem(original: original, trashed: elsewhere)

        let report = CleanupRestorer(homeDirectory: home.url).putBack(makeEntry([item]))

        #expect(report.failed.map(\.reason) == [.notRestorable])
        #expect(exists(elsewhere))
        #expect(!exists(original))
    }

    @Test("only the restored items of a partly successful put back are marked")
    func marksOnlyRestoredItems() throws {
        let home = try FakeHome()
        try home.folder("Documents")
        let trashedA = try home.file(".Trash/a.txt")
        let originalA = home.url.appendingPathComponent("Documents/a.txt")
        let trashedB = home.url.appendingPathComponent(".Trash/b.txt")
        let originalB = home.url.appendingPathComponent("Documents/b.txt")
        let entry = makeEntry([
            historyItem(original: originalA, trashed: trashedA),
            historyItem(original: originalB, trashed: trashedB),
        ])

        let report = CleanupRestorer(homeDirectory: home.url).putBack(entry)

        #expect(report.restored.map(\.originalPath) == [originalA.path])
        #expect(report.entry.items.map(\.isRestored) == [true, false])
        #expect(report.entry.restorableItems.map(\.originalPath) == [originalB.path])
    }

    @Test("put back of selected ids leaves the other items alone")
    func putsBackSelectedIDs() throws {
        let home = try FakeHome()
        try home.folder("Documents")
        let trashedA = try home.file(".Trash/a.txt")
        let trashedB = try home.file(".Trash/b.txt")
        let originalA = home.url.appendingPathComponent("Documents/a.txt")
        let originalB = home.url.appendingPathComponent("Documents/b.txt")
        let entry = makeEntry([
            historyItem(original: originalA, trashed: trashedA),
            historyItem(original: originalB, trashed: trashedB),
        ])

        let report = CleanupRestorer(homeDirectory: home.url).putBack([originalB.path], in: entry)

        #expect(report.restored.map(\.originalPath) == [originalB.path])
        #expect(exists(trashedA))
        #expect(exists(originalB))
        #expect(report.entry.items.map(\.isRestored) == [false, true])
    }

    // MARK: CleanupHistoryStore

    @Test("the store round-trips entries through its JSON file")
    func storeRoundTrip() async throws {
        let home = try FakeHome()
        let fileURL = home.url.appendingPathComponent("History/CleanupHistory.json")
        let original = URL(fileURLWithPath: "/Users/someone/Library/Caches/a")
        let first = makeEntry([historyItem(original: original, trashed: URL(fileURLWithPath: "/Users/someone/.Trash/a"))])
        let second = makeEntry([], date: Self.date.addingTimeInterval(3_600))

        let writer = CleanupHistoryStore(fileURL: fileURL)
        await writer.record(first)
        await writer.record(second)
        await writer.update(first.markingRestored([original.path]))

        let reloaded = await CleanupHistoryStore(fileURL: fileURL).entries()
        #expect(exists(fileURL))
        #expect(reloaded.map(\.id) == [second.id, first.id])
        #expect(reloaded.last == first.markingRestored([original.path]))
        #expect(reloaded.last?.items.first?.isRestored == true)
    }

    @Test("the store keeps only the newest entries up to its limit")
    func storeCapsAtLimit() async throws {
        let home = try FakeHome()
        let fileURL = home.url.appendingPathComponent("CleanupHistory.json")
        let entries = (0..<5).map { makeEntry([], date: Self.date.addingTimeInterval(Double($0) * 60)) }
        let store = CleanupHistoryStore(fileURL: fileURL, limit: 3)

        var latest: [CleanupHistoryEntry] = []
        for entry in entries { latest = await store.record(entry) }

        let expected = entries.reversed().prefix(3).map(\.id)
        #expect(latest.map(\.id) == expected)
        #expect(await CleanupHistoryStore(fileURL: fileURL, limit: 3).entries().map(\.id) == expected)
    }

    @Test("an unreadable history file is set aside and reads as empty")
    func storeSetsAsideUnreadableFile() async throws {
        let home = try FakeHome()
        let fileURL = try home.file("CleanupHistory.json")

        let entries = await CleanupHistoryStore(fileURL: fileURL).entries()

        #expect(entries.isEmpty)
        #expect(exists(fileURL.appendingPathExtension("unreadable")))
    }
}
