import Foundation
import Testing
@testable import MaintenanceCore

@Suite("Disk usage changes")
struct DiskUsageChangeTests {
    private static let megabyte: Int64 = 1_024 * 1_024
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let hour: TimeInterval = 3_600
    /// Never touched on disk: the detector works on paths only.
    private static let root = URL(fileURLWithPath: "/DiskUsageChangeTests/root", isDirectory: true)

    // MARK: Tree helpers

    private static func path(_ relative: String) -> String {
        root.appendingPathComponent(relative).path
    }

    private static func file(_ relative: String, mb: Int64) -> DiskUsageNode {
        let url = root.appendingPathComponent(relative)
        return DiskUsageNode(url: url, name: url.lastPathComponent, kind: .file, sizeInBytes: mb * megabyte, fileCount: 1)
    }

    private static func folder(_ relative: String, _ children: [DiskUsageNode]) -> DiskUsageNode {
        let url = relative.isEmpty ? root : root.appendingPathComponent(relative)
        return DiskUsageNode(
            url: url, name: url.lastPathComponent, kind: .folder,
            sizeInBytes: children.reduce(0) { $0 + $1.sizeInBytes },
            fileCount: children.reduce(0) { $0 + $1.fileCount },
            children: children.sorted(by: DiskUsageNode.largestFirst)
        )
    }

    /// Baseline sizes in megabytes keyed by relative path; the root is included.
    private static func snapshot(_ sizesInMB: [String: Int64], takenAt: Date = now.addingTimeInterval(-2 * 86_400)) -> DiskUsageSnapshot {
        var sizes = Dictionary(uniqueKeysWithValues: sizesInMB.map { (path($0.key), $0.value * megabyte) })
        sizes[root.path] = sizesInMB.filter { !$0.key.contains("/") }.values.reduce(0, +) * megabyte
        return DiskUsageSnapshot(rootPath: root.path, takenAt: takenAt, sizes: sizes)
    }

    private static func snapshot(at date: Date) -> DiskUsageSnapshot {
        DiskUsageSnapshot(rootPath: root.path, takenAt: date, sizes: [root.path: 1])
    }

    // MARK: Baseline

    @Test("baseline is the newest snapshot at least a day old")
    func baselinePrefersDayOld() {
        let history = [
            Self.snapshot(at: Self.now.addingTimeInterval(-72 * Self.hour)),
            Self.snapshot(at: Self.now.addingTimeInterval(-25 * Self.hour)),
            Self.snapshot(at: Self.now.addingTimeInterval(-1 * Self.hour)),
        ]

        let baseline = DiskUsageChangeDetector.baseline(in: history, now: Self.now)

        #expect(baseline?.takenAt == Self.now.addingTimeInterval(-25 * Self.hour))
    }

    @Test("without a day-old snapshot the most recent earlier one is used")
    func baselineFallsBackToPrevious() {
        let history = [
            Self.snapshot(at: Self.now.addingTimeInterval(-5 * Self.hour)),
            Self.snapshot(at: Self.now.addingTimeInterval(-1 * Self.hour)),
            Self.snapshot(at: Self.now.addingTimeInterval(Self.hour)),
        ]

        let baseline = DiskUsageChangeDetector.baseline(in: history, now: Self.now)

        #expect(baseline?.takenAt == Self.now.addingTimeInterval(-1 * Self.hour))
    }

    @Test("no history means no baseline")
    func baselineEmpty() {
        #expect(DiskUsageChangeDetector.baseline(in: [], now: Self.now) == nil)
    }

    // MARK: Changes

    @Test("growth of 100 MB or more is listed, smaller growth is ignored")
    func listsOnlySignificantGrowth() {
        let baseline = Self.snapshot(["Big": 200, "Small": 200, "Edge": 200])
        let tree = Self.folder("", [
            Self.file("Big", mb: 450),
            Self.file("Small", mb: 299),
            Self.file("Edge", mb: 300),
        ])

        let changes = DiskUsageChangeDetector.changes(from: baseline, to: tree)

        #expect(changes.grown.map(\.path) == [Self.path("Big"), Self.path("Edge")])
        #expect(changes.grown.first?.deltaBytes == 250 * Self.megabyte)
        #expect(changes.grown.first?.currentBytes == 450 * Self.megabyte)
        #expect(changes.shrunk.isEmpty)
        #expect(changes.since == baseline.takenAt)
    }

    @Test("a folder and the child explaining its growth are not both listed")
    func narrowsToDeepestExplainingChild() {
        let baseline = Self.snapshot([
            "A": 1_000, "A/B": 500, "A/B/C": 400, "A/B/E": 100, "A/F": 500,
        ])
        let tree = Self.folder("", [
            Self.folder("A", [
                Self.folder("A/B", [Self.file("A/B/C", mb: 850), Self.file("A/B/E", mb: 100)]),
                Self.file("A/F", mb: 550),
            ]),
        ])

        let changes = DiskUsageChangeDetector.changes(from: baseline, to: tree)

        // A grew 500 MB; B explains 90% of it and C all of B's, so only C is listed.
        #expect(changes.grown.map(\.path) == [Self.path("A/B/C")])
        #expect(changes.grown.first?.deltaBytes == 450 * Self.megabyte)
    }

    @Test("a folder whose growth is spread over its children is listed once, without them")
    func keepsParentWhenNoChildExplains() {
        let baseline = Self.snapshot(["A": 400, "A/X": 200, "A/Y": 200])
        let tree = Self.folder("", [
            Self.folder("A", [Self.file("A/X", mb: 500), Self.file("A/Y", mb: 500)]),
        ])

        let changes = DiskUsageChangeDetector.changes(from: baseline, to: tree)

        #expect(changes.grown.map(\.path) == [Self.path("A")])
        #expect(changes.grown.first?.deltaBytes == 600 * Self.megabyte)
    }

    @Test("shrunk and removed entries are listed largest shrink first")
    func listsShrinkage() {
        let baseline = Self.snapshot(["Shrunk": 600, "Gone": 300, "Steady": 500])
        let tree = Self.folder("", [
            Self.file("Shrunk", mb: 100),
            Self.file("Steady", mb: 520),
        ])

        let changes = DiskUsageChangeDetector.changes(from: baseline, to: tree)

        #expect(changes.grown.isEmpty)
        #expect(changes.shrunk.map(\.path) == [Self.path("Shrunk"), Self.path("Gone")])
        #expect(changes.shrunk.map(\.deltaBytes) == [-500 * Self.megabyte, -300 * Self.megabyte])
        #expect(changes.shrunk.last?.currentBytes == 0)
    }

    // MARK: Store

    @Test("the snapshot store keeps the last eight snapshots per root, oldest first")
    func storeKeepsLastEight() throws {
        let home = try FakeHome()
        let store = DiskUsageSnapshotStore(directory: home.url.appendingPathComponent("Snapshots", isDirectory: true))
        let dates = (0..<10).map { Self.now.addingTimeInterval(Double($0) * Self.hour) }

        for date in dates.reversed() { store.save(Self.snapshot(at: date)) }

        let history = store.history(for: Self.root.path)
        #expect(DiskUsageSnapshotStore.maximumSnapshotsPerRoot == 8)
        #expect(history.map(\.takenAt) == Array(dates.suffix(8)))
        #expect(store.history(for: "/DiskUsageChangeTests/other").isEmpty)
    }

    @Test("recording a scan compares with the saved baseline and then saves the scan")
    func storeRecordsScan() throws {
        let home = try FakeHome()
        let store = DiskUsageSnapshotStore(directory: home.url.appendingPathComponent("Snapshots", isDirectory: true))
        let before = Self.folder("", [Self.file("Big", mb: 200)])
        let after = Self.folder("", [Self.file("Big", mb: 500)])

        let first = store.recordScan(before, at: Self.now.addingTimeInterval(-2 * 86_400))
        let second = store.recordScan(after, at: Self.now)

        #expect(first == nil)
        #expect(second?.grown.map(\.path) == [Self.path("Big")])
        #expect(store.history(for: Self.root.path).count == 2)
    }
}
