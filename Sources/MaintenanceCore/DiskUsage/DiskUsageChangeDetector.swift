import Foundation

/// Pure "What grew?" logic: picks the baseline snapshot and lists the entries that explain the change,
/// without counting a folder and the child that accounts for its change twice.
public enum DiskUsageChangeDetector {
    /// Changes smaller than this are noise.
    public static let minimumChange: Int64 = 100 * 1_024 * 1_024
    /// A child that explains at least this share of its parent's change is listed instead of the parent.
    public static let explainingShare = 0.8
    /// Snapshots at least this old are preferred as the baseline.
    public static let preferredBaselineAge: TimeInterval = 86_400
    public static let maximumGrown = 10
    public static let maximumShrunk = 5

    /// The most recent snapshot at least a day older than `now`, else the most recent one. Nil when empty.
    public static func baseline(in history: [DiskUsageSnapshot], now: Date) -> DiskUsageSnapshot? {
        let newestFirst = history.filter { $0.takenAt <= now }.sorted { $0.takenAt > $1.takenAt }
        return newestFirst.first { now.timeIntervalSince($0.takenAt) >= preferredBaselineAge } ?? newestFirst.first
    }

    /// Changes between `baseline` and the freshly scanned `tree`. Paths outside the snapshot's
    /// recorded set count as 0 there (they were below the snapshot's size floor).
    public static func changes(from baseline: DiskUsageSnapshot, to tree: DiskUsageNode) -> DiskUsageChanges {
        let current = DiskUsageSnapshot(tree: tree, takenAt: baseline.takenAt).sizes
        var deltas: [String: (delta: Int64, current: Int64)] = [:]
        for path in Set(current.keys).union(baseline.sizes.keys) where path != tree.id {
            let now = current[path] ?? DiskUsageSnapshot.size(ofPath: path, in: tree)
            deltas[path] = (now - (baseline.sizes[path] ?? 0), now)
        }
        let index = ChildIndex(paths: Array(deltas.keys), rootPath: tree.id)
        let deltaOf: (String) -> Int64 = { deltas[$0]?.delta ?? 0 }
        let change: (String) -> DiskUsageChange = { path in
            DiskUsageChange(path: path, deltaBytes: deltaOf(path), currentBytes: deltas[path]?.current ?? 0)
        }
        let grown = explaining(sign: 1, index: index, delta: deltaOf).map(change)
            .sorted { $0.deltaBytes > $1.deltaBytes }
        let shrunk = explaining(sign: -1, index: index, delta: deltaOf).map(change)
            .sorted { $0.deltaBytes < $1.deltaBytes }
        return DiskUsageChanges(
            since: baseline.takenAt, grown: Array(grown.prefix(maximumGrown)), shrunk: Array(shrunk.prefix(maximumShrunk))
        )
    }

    /// Top-down: the first entry on each branch whose change (in `sign`'s direction) reaches the
    /// minimum is listed, narrowed to its deepest descendant explaining ≥ 80% of it.
    private static func explaining(sign: Int64, index: ChildIndex, delta: (String) -> Int64) -> [String] {
        var result: [String] = []
        var pending = index.children(of: index.rootPath)
        while let path = pending.popLast() {
            if sign * delta(path) >= minimumChange {
                result.append(narrowed(path, sign: sign, index: index, delta: delta))
            } else {
                pending += index.children(of: path)
            }
        }
        return result
    }

    private static func narrowed(_ path: String, sign: Int64, index: ChildIndex, delta: (String) -> Int64) -> String {
        var current = path
        while true {
            let target = Double(sign * delta(current)) * explainingShare
            guard let child = index.children(of: current).first(where: { Double(sign * delta($0)) >= target })
            else { return current }
            current = child
        }
    }
}

/// Parent path → recorded child paths, built from a flat path list.
private struct ChildIndex {
    let rootPath: String
    private let childrenByParent: [String: [String]]

    init(paths: [String], rootPath: String) {
        self.rootPath = rootPath
        childrenByParent = Dictionary(grouping: paths) { ($0 as NSString).deletingLastPathComponent }
    }

    func children(of path: String) -> [String] {
        childrenByParent[path] ?? []
    }
}
