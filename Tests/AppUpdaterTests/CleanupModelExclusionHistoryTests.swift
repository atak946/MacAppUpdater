import Foundation
import MaintenanceCore
import Testing
@testable import AppUpdater

@MainActor
@Suite("CleanupModel exclusions and history")
struct CleanupModelExclusionHistoryTests {
    /// A root that doesn't exist, so canonical paths stay as written (no /tmp → /private/tmp).
    private static let base = URL(fileURLWithPath: "/CleanupModelExclusionHistoryTests", isDirectory: true)

    private static func item(_ name: String, _ category: CleanupCategory, size: Int64) -> CleanupItem {
        CleanupItem(url: base.appendingPathComponent(name), category: category, displayName: name, sizeInBytes: size)
    }

    private static let cacheA = item("a", .userCaches, size: 100)
    private static let cacheB = item("b", .userCaches, size: 50)
    private static let archive = item("c", .xcodeArchives, size: 1_000)
    private static let report = CleanupScanReport(
        groups: [
            CleanupGroup(category: .xcodeArchives, items: [archive]),
            CleanupGroup(category: .userCaches, items: [cacheA, cacheB]),
        ],
        scannedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )

    private func makeDefaults() throws -> UserDefaults {
        try #require(TestDefaults.suite(named: "CleanupExclusionHistory.\(UUID().uuidString)"))
    }

    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("CleanupModelExclusionHistoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: Exclusions

    @Test("Don't Suggest Again drops the item from the report and the selection")
    func excludeRemovesFromReportAndSelection() async throws {
        let model = CleanupModel(
            scanner: FakeCleanupScanner(reports: [Self.report]), cleaner: FakeCleanupCleaner(), defaults: try makeDefaults()
        )
        await model.scan()
        #expect(model.isSelected(Self.cacheA))

        model.excludeFromSuggestions(Self.cacheA)

        let ids = model.report?.groups.flatMap(\.items).map(\.id) ?? []
        #expect(!ids.contains(Self.cacheA.id))
        #expect(ids.contains(Self.cacheB.id))
        #expect(model.selection == [Self.cacheB.id])
        if case .ready(let shown) = model.state {
            #expect(shown == model.report)
        } else {
            Issue.record("Expected the ready state, got \(model.state)")
        }
    }

    @Test("excluding the last item of a category drops the whole group")
    func excludeDropsEmptyGroup() async throws {
        let model = CleanupModel(
            scanner: FakeCleanupScanner(reports: [Self.report]), cleaner: FakeCleanupCleaner(), defaults: try makeDefaults()
        )
        await model.scan()

        model.excludeFromSuggestions(Self.archive)

        #expect(model.report?.groups.map(\.category) == [.userCaches])
    }

    @Test("an excluded item stays hidden after a rescan and in a new model over the same defaults")
    func exclusionSurvivesRescan() async throws {
        let defaults = try makeDefaults()
        let model = CleanupModel(scanner: FakeCleanupScanner(reports: [Self.report]), cleaner: FakeCleanupCleaner(), defaults: defaults)
        await model.scan()
        model.excludeFromSuggestions(Self.cacheA)

        await model.scan()

        #expect(model.report?.groups.flatMap(\.items).contains(Self.cacheA) == false)
        #expect(!model.selection.contains(Self.cacheA.id))

        let fresh = CleanupModel(scanner: FakeCleanupScanner(reports: [Self.report]), cleaner: FakeCleanupCleaner(), defaults: defaults)
        await fresh.scan()
        #expect(fresh.report?.groups.flatMap(\.items).contains(Self.cacheA) == false)
    }

    // MARK: History

    @Test("a clean records a history entry in the store")
    func cleanRecordsHistory() async throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CleanupHistoryStore(fileURL: directory.appendingPathComponent("CleanupHistory.json"))
        let model = CleanupModel(
            scanner: FakeCleanupScanner(reports: [Self.report]), cleaner: FakeCleanupCleaner(),
            defaults: try makeDefaults(), history: store
        )
        await model.scan()

        await model.cleanSelected()

        let saved = await store.entries()
        #expect(saved.count == 1)
        let entry = try #require(saved.first)
        #expect(Set(entry.items.map(\.originalPath)) == [Self.cacheA.url.path, Self.cacheB.url.path])
        #expect(entry.reclaimedBytes == 150)
        #expect(entry.bytesByCategory == [CleanupCategory.userCaches.rawValue: 150])
        #expect(model.historyEntries.map(\.id) == [entry.id])
        #expect(model.lastCleanEntryID == entry.id)
    }

    @Test("a clean that removes nothing records no history")
    func failedCleanRecordsNothing() async throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CleanupHistoryStore(fileURL: directory.appendingPathComponent("CleanupHistory.json"))
        let model = CleanupModel(
            scanner: FakeCleanupScanner(reports: [Self.report]),
            cleaner: FakeCleanupCleaner(failing: [Self.cacheA.id, Self.cacheB.id]),
            defaults: try makeDefaults(), history: store
        )
        await model.scan()

        await model.cleanSelected()

        #expect(await store.entries().isEmpty)
        #expect(model.lastCleanEntryID == nil)
    }

    // MARK: Unattended

    @Test("unattended cleanup never includes permanent categories or logs")
    func unattendedCategoriesAreSafe() {
        let categories = CleanupModel.unattendedCategories

        #expect(!categories.isEmpty)
        #expect(!categories.contains(.logs))
        #expect(categories.allSatisfy { !$0.isPermanent })
        #expect(categories.allSatisfy { $0.isSelectedByDefault })
        #expect(!categories.contains(.trash))
        #expect(categories.contains(.userCaches))
    }
}
