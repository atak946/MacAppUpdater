import Foundation

/// A compact record of one finished disk usage scan: allocated bytes per path for the scanned root
/// and the entries a few levels below it. Persisted so a later scan can say what grew.
public struct DiskUsageSnapshot: Codable, Sendable, Hashable {
    /// How many levels below the root are recorded.
    public static let maximumDepth = 3
    /// Smaller entries are left out to keep the file small.
    public static let minimumSize: Int64 = 50 * 1_024 * 1_024

    /// Path of the scanned root.
    public let rootPath: String
    public let takenAt: Date
    /// Absolute path → allocated bytes. Includes the root itself.
    public let sizes: [String: Int64]

    public init(rootPath: String, takenAt: Date, sizes: [String: Int64]) {
        self.rootPath = rootPath
        self.takenAt = takenAt
        self.sizes = sizes
    }

    /// Records `root` and every file or folder down to `maximumDepth` of at least `minimumSize`.
    public init(tree root: DiskUsageNode, takenAt: Date) {
        var sizes: [String: Int64] = [root.id: root.sizeInBytes]
        Self.collect(root.children, depth: 1, minimumSize: Self.minimumSize, into: &sizes)
        self.init(rootPath: root.id, takenAt: takenAt, sizes: sizes)
    }

    /// The current size of `path` in `root`, or 0 when it is no longer there. Walks down by path prefix.
    static func size(ofPath path: String, in root: DiskUsageNode) -> Int64 {
        root.chain(toPath: path)?.last?.sizeInBytes ?? 0
    }

    private static func collect(
        _ nodes: [DiskUsageNode], depth: Int, minimumSize: Int64, into sizes: inout [String: Int64]
    ) {
        guard depth <= maximumDepth else { return }
        // Children are largest first, so the first one below the limit ends the level.
        for node in nodes where node.kind != .smallFiles {
            guard node.sizeInBytes >= minimumSize else { break }
            sizes[node.id] = node.sizeInBytes
            if node.isFolder { collect(node.children, depth: depth + 1, minimumSize: minimumSize, into: &sizes) }
        }
    }
}

/// One line of "What grew?": a path and how much it changed since the baseline snapshot.
public struct DiskUsageChange: Identifiable, Sendable, Hashable {
    public var id: String { path }
    public let path: String
    /// Positive when the entry grew.
    public let deltaBytes: Int64
    /// Current allocated size (0 when the entry is gone).
    public let currentBytes: Int64

    public init(path: String, deltaBytes: Int64, currentBytes: Int64) {
        self.path = path
        self.deltaBytes = deltaBytes
        self.currentBytes = currentBytes
    }
}

/// Growth and shrinkage between a baseline snapshot and the current tree.
public struct DiskUsageChanges: Sendable, Hashable {
    /// When the baseline snapshot was taken.
    public let since: Date
    /// Largest growth first.
    public let grown: [DiskUsageChange]
    /// Largest shrinkage first.
    public let shrunk: [DiskUsageChange]

    public init(since: Date, grown: [DiskUsageChange], shrunk: [DiskUsageChange]) {
        self.since = since
        self.grown = grown
        self.shrunk = shrunk
    }

    public var isEmpty: Bool { grown.isEmpty && shrunk.isEmpty }
}
