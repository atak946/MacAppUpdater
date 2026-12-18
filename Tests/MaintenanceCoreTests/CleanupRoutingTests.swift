import Foundation
import Testing
@testable import MaintenanceCore

// MARK: - Fakes

/// Records every batch it is asked to clean; fails items whose name is in `failingNames` and
/// reports a Trash location for the others when `trashes` is set.
private final class RecordingPerformer: CleanupPerforming, @unchecked Sendable {
    private let lock = NSLock()
    private var recordedBatches: [[CleanupItem]] = []
    private let failingNames: Set<String>
    private let trashes: Bool

    init(failingNames: Set<String> = [], trashes: Bool = false) {
        self.failingNames = failingNames
        self.trashes = trashes
    }

    var batches: [[CleanupItem]] { lock.withLock { recordedBatches } }
    var cleanedNames: [String] { batches.flatMap { $0.map(\.url.lastPathComponent) } }

    func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        lock.withLock { recordedBatches.append(items) }
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        var trashed: [CleanupItem.ID: URL] = [:]
        for item in items {
            let succeeds = !failingNames.contains(item.url.lastPathComponent)
            progress(item, succeeds)
            if succeeds {
                removed.append(item)
                if trashes { trashed[item.id] = URL(fileURLWithPath: "/Trash/\(item.url.lastPathComponent)") }
            } else {
                failed.append(CleanupFailure(item: item, reason: "Simulated failure"))
            }
        }
        return CleanupResult(removed: removed, failed: failed, trashedLocations: trashed)
    }
}

/// Collects progress callbacks in call order.
private final class RoutingProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(String, Bool)] = []

    func record(_ item: CleanupItem, _ succeeded: Bool) {
        lock.withLock { entries.append((item.url.lastPathComponent, succeeded)) }
    }

    var names: [String] { lock.withLock { entries.map(\.0) } }
    var outcomes: [Bool] { lock.withLock { entries.map(\.1) } }
}

/// A prefetcher with canned items (or a failure) that counts its calls.
private final class FakePrefetcher: CleanupPrefetching, @unchecked Sendable {
    struct Failure: Error {}

    private let lock = NSLock()
    private var callCount = 0
    private let result: [CleanupItem]?

    /// `nil` items make the prefetcher throw.
    init(items: [CleanupItem]?) {
        result = items
    }

    var calls: Int { lock.withLock { callCount } }

    func items() async throws -> [CleanupItem] {
        lock.withLock { callCount += 1 }
        guard let result else { throw Failure() }
        return result
    }
}

private func routingItem(_ name: String, category: CleanupCategory, size: Int64 = 10) -> CleanupItem {
    CleanupItem(
        url: URL(fileURLWithPath: "/tmp/cleanup-routing-tests/\(name)"),
        category: category, displayName: name, sizeInBytes: size
    )
}

// MARK: - Routing

@Suite("Routing cleanup performer")
struct RoutingCleanupPerformerTests {
    @Test("Items go to the performer of their category; others go to inner")
    func routesByCategory() async {
        let inner = RecordingPerformer()
        let homebrew = RecordingPerformer()
        let docker = RecordingPerformer()
        let router = RoutingCleanupPerformer(inner: inner, homebrew: homebrew, routes: [.dockerData: docker])
        let items = [
            routingItem("cache", category: .userCaches),
            routingItem("mtr", category: .homebrewOldVersions),
            routingItem("images", category: .dockerData),
            routingItem("log", category: .logs),
        ]

        let result = await router.clean(items)

        #expect(inner.cleanedNames == ["cache", "log"])
        #expect(homebrew.cleanedNames == ["mtr"])
        #expect(docker.cleanedNames == ["images"])
        #expect(result.removed.map(\.displayName) == ["cache", "mtr", "images", "log"])
    }

    @Test("Consecutive items with the same route are cleaned together and progress keeps item order")
    func preservesOrderAcrossRuns() async {
        let inner = RecordingPerformer()
        let homebrew = RecordingPerformer()
        let router = RoutingCleanupPerformer(inner: inner, homebrew: homebrew)
        let items = [
            routingItem("a", category: .userCaches),
            routingItem("b", category: .logs),
            routingItem("c", category: .homebrewOldVersions),
            routingItem("d", category: .homebrewOldVersions),
            routingItem("e", category: .trash),
        ]
        let log = RoutingProgressLog()

        _ = await router.clean(items) { item, succeeded in log.record(item, succeeded) }

        #expect(log.names == ["a", "b", "c", "d", "e"])
        #expect(inner.batches.map { $0.map(\.displayName) } == [["a", "b"], ["e"]])
        #expect(homebrew.batches.map { $0.map(\.displayName) } == [["c", "d"]])
        #expect(router.runs(of: items).map { $0.map(\.displayName) } == [["a", "b"], ["c", "d"], ["e"]])
    }

    @Test("Results, failures and Trash locations from every performer are merged")
    func mergesResults() async {
        let inner = RecordingPerformer(failingNames: ["locked"], trashes: true)
        let homebrew = RecordingPerformer(failingNames: ["node"])
        let router = RoutingCleanupPerformer(inner: inner, homebrew: homebrew)
        let cache = routingItem("cache", category: .userCaches, size: 100)
        let locked = routingItem("locked", category: .userCaches, size: 5)
        let mtr = routingItem("mtr", category: .homebrewOldVersions, size: 30)
        let node = routingItem("node", category: .homebrewOldVersions, size: 7)
        let log = routingItem("log", category: .logs, size: 1)
        let progress = RoutingProgressLog()

        let result = await router.clean([cache, locked, mtr, node, log]) { item, ok in progress.record(item, ok) }

        #expect(result.removed == [cache, mtr, log])
        #expect(result.failed.map(\.item) == [locked, node])
        #expect(result.reclaimedBytes == 131)
        #expect(result.trashedLocations.count == 2)
        #expect(result.trashedLocations[cache.id]?.lastPathComponent == "cache")
        #expect(result.trashedLocations[log.id]?.lastPathComponent == "log")
        #expect(result.trashedLocations[mtr.id] == nil)
        #expect(progress.outcomes == [true, false, true, false, true])
    }

    @Test("An explicit route for Homebrew wins over the homebrew argument")
    func explicitHomebrewRouteWins() async {
        let inner = RecordingPerformer()
        let homebrew = RecordingPerformer()
        let explicit = RecordingPerformer()
        let router = RoutingCleanupPerformer(
            inner: inner, homebrew: homebrew, routes: [.homebrewOldVersions: explicit]
        )

        _ = await router.clean([routingItem("mtr", category: .homebrewOldVersions)])

        #expect(explicit.cleanedNames == ["mtr"])
        #expect(homebrew.batches.isEmpty)
        #expect(inner.batches.isEmpty)
    }

    @Test("No items means no performer is called")
    func emptyInput() async {
        let inner = RecordingPerformer()
        let homebrew = RecordingPerformer()
        let router = RoutingCleanupPerformer(inner: inner, homebrew: homebrew)

        let result = await router.clean([])

        #expect(result.removed.isEmpty && result.failed.isEmpty)
        #expect(inner.batches.isEmpty && homebrew.batches.isEmpty)
    }
}

// MARK: - Scanner prefetchers

@Suite("Scanner prefetchers")
struct ScannerPrefetcherTests {
    private func dockerItem(_ kind: DockerDataKind, size: Int64) -> CleanupItem {
        CleanupItem(url: kind.url, category: .dockerData, displayName: kind.displayName, sizeInBytes: size)
    }

    private func scanner(home: FakeHome, prefetchers: [CleanupCategory: any CleanupPrefetching]) -> FileSystemCleanupScanner {
        FileSystemCleanupScanner(homeDirectory: home.url, now: { FakeHome.now }, prefetchers: prefetchers)
    }

    @Test("Prefetched items appear as their category's group, largest first")
    func prefetchedItemsBecomeGroup() async throws {
        let home = try FakeHome()
        let docker = FakePrefetcher(items: [
            dockerItem(.buildCache, size: 200), dockerItem(.unusedImages, size: 900),
        ])

        let report = try await scanner(home: home, prefetchers: [.dockerData: docker])
            .scan(categories: [.dockerData]) { _ in }

        #expect(docker.calls == 1)
        #expect(report.items(.dockerData).map(\.url) == [DockerDataKind.unusedImages.url, DockerDataKind.buildCache.url])
        #expect(report.groups.first { $0.category == .dockerData }?.totalSize == 1100)
    }

    @Test("A failing prefetcher only empties its own category")
    func failingPrefetcherIsIsolated() async throws {
        let home = try FakeHome()
        let docker = FakePrefetcher(items: [dockerItem(.unusedImages, size: 500)])
        let simulators = FakePrefetcher(items: nil)

        let report = try await scanner(home: home, prefetchers: [.dockerData: docker, .simulators: simulators])
            .scan(categories: [.dockerData, .simulators]) { _ in }

        #expect(simulators.calls == 1)
        #expect(report.items(.simulators).isEmpty)
        #expect(report.items(.dockerData).count == 1)
    }

    @Test("Prefetchers of categories that were not requested are not called")
    func unrequestedPrefetcherNotCalled() async throws {
        let home = try FakeHome()
        let docker = FakePrefetcher(items: [dockerItem(.unusedImages, size: 500)])
        let rust = FakePrefetcher(items: [routingItem("nightly", category: .rustToolchains)])

        let report = try await scanner(home: home, prefetchers: [.dockerData: docker, .rustToolchains: rust])
            .scan(categories: [.dockerData]) { _ in }

        #expect(rust.calls == 0)
        #expect(report.items(.rustToolchains).isEmpty)
        #expect(report.items(.dockerData).count == 1)
    }

    @Test("A requested category without a prefetcher finds nothing")
    func missingPrefetcherFindsNothing() async throws {
        let home = try FakeHome()
        let report = try await scanner(home: home, prefetchers: [:]).scan(categories: [.dockerData]) { _ in }
        #expect(report.items(.dockerData).isEmpty)
    }
}

// MARK: - Cleanup history

@Suite("Cleanup history")
struct CleanupHistoryTests {
    private static let date = Date(timeIntervalSince1970: 1_800_000_000)

    private func entry(_ bytes: Int64 = 1) -> CleanupHistoryEntry {
        CleanupHistoryEntry(date: Self.date, reclaimedBytes: bytes, bytesByCategory: [:], items: [])
    }

    @Test("Recording puts the new entry first and keeps at most `limit`")
    func recordingNewestFirst() {
        let first = entry(1), second = entry(2), third = entry(3)
        var list: [CleanupHistoryEntry] = []
        list = CleanupHistory.recording(first, into: list, limit: 2)
        list = CleanupHistory.recording(second, into: list, limit: 2)
        list = CleanupHistory.recording(third, into: list, limit: 2)

        #expect(list.map(\.id) == [third.id, second.id])
        #expect(CleanupHistory.recording(first, into: [], limit: 0).isEmpty)
    }

    @Test("Recording an entry again moves it to the front without duplicating it")
    func recordingDeduplicates() {
        let first = entry(1), second = entry(2)
        let list = CleanupHistory.recording(first, into: [second, first])
        #expect(list.map(\.id) == [first.id, second.id])
    }

    @Test("Replacing swaps the entry with the same id and ignores unknown ones")
    func replacing() {
        let original = entry(1), other = entry(2)
        let updated = CleanupHistoryEntry(
            id: original.id, date: Self.date, reclaimedBytes: 99, bytesByCategory: [:], items: []
        )
        #expect(CleanupHistory.replacing(updated, in: [other, original]).map(\.reclaimedBytes) == [2, 99])
        #expect(CleanupHistory.replacing(entry(5), in: [other]).map(\.reclaimedBytes) == [2])
    }

    @Test("No entry is built when nothing was removed")
    func noEntryWhenNothingRemoved() {
        let failure = CleanupFailure(item: routingItem("x", category: .logs), reason: "nope")
        #expect(CleanupHistoryEntry(result: CleanupResult(removed: [], failed: [failure])) == nil)
    }

    @Test("Entry maps removed items, Trash paths and bytes per category")
    func entryFromResult() throws {
        let cache = routingItem("cache", category: .userCaches, size: 100)
        let log = routingItem("log", category: .logs, size: 30)
        let otherCache = routingItem("other", category: .userCaches, size: 20)
        let images = CleanupItem(
            url: DockerDataKind.unusedImages.url, category: .dockerData, displayName: "Unused images", sizeInBytes: 500
        )
        let result = CleanupResult(
            removed: [cache, log, otherCache, images], failed: [],
            trashedLocations: [cache.id: URL(fileURLWithPath: "/Users/someone/.Trash/cache")]
        )

        let entry = try #require(CleanupHistoryEntry(result: result, date: Self.date))

        #expect(entry.date == Self.date)
        #expect(entry.reclaimedBytes == 650)
        #expect(entry.bytesByCategory == [
            CleanupCategory.userCaches.rawValue: 120, CleanupCategory.logs.rawValue: 30,
            CleanupCategory.dockerData.rawValue: 500,
        ])
        #expect(entry.categories == [.dockerData, .userCaches, .logs])
        #expect(entry.items.map(\.originalPath) == [
            cache.url.path, log.url.path, otherCache.url.path, DockerDataKind.unusedImages.url.absoluteString,
        ])
        #expect(entry.items[0].trashedPath == "/Users/someone/.Trash/cache")
        #expect(entry.items[1].trashedPath == nil)
        #expect(entry.items.map(\.isRestored) == [false, false, false, false])
    }

    @Test("Put Back needs a Trash path, an unrestored item and a file path")
    func canPutBack() {
        let trashed = CleanupHistoryItem(
            originalPath: "/Users/someone/cache", trashedPath: "/Users/someone/.Trash/cache",
            category: .userCaches, sizeInBytes: 1, displayName: "cache"
        )
        let deleted = CleanupHistoryItem(
            originalPath: "/Users/someone/log", trashedPath: nil, category: .logs, sizeInBytes: 1, displayName: "log"
        )
        let nonFile = CleanupHistoryItem(
            originalPath: DockerDataKind.unusedImages.url.absoluteString, trashedPath: "/somewhere",
            category: .dockerData, sizeInBytes: 1, displayName: "images"
        )

        #expect(trashed.canPutBack)
        #expect(!trashed.markedRestored().canPutBack)
        #expect(!deleted.canPutBack)
        #expect(!nonFile.canPutBack)

        let entry = CleanupHistoryEntry(
            date: Self.date, reclaimedBytes: 3, bytesByCategory: [:], items: [trashed, deleted, nonFile]
        )
        #expect(entry.canPutBack)
        #expect(entry.restorableItems == [trashed])

        let restored = entry.markingRestored([trashed.id])
        #expect(restored.id == entry.id)
        #expect(!restored.canPutBack)
        #expect(restored.items.map(\.isRestored) == [true, false, false])
    }

    @Test("Unknown category keys are skipped")
    func unknownCategoryKeys() {
        let entry = CleanupHistoryEntry(
            date: Self.date, reclaimedBytes: 3, bytesByCategory: [CleanupCategory.logs.rawValue: 2, "somethingFromTheFuture": 9], items: []
        )
        #expect(entry.categories == [.logs])
    }
}
