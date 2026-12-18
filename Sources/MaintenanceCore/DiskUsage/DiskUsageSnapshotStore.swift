import CryptoKit
import Foundation
import os

/// Keeps the last few disk usage snapshots per scanned folder as JSON under
/// `~/Library/Application Support/MacAppUpdater/DiskUsageSnapshots/`. Synchronous file I/O:
/// call it off the main actor.
public struct DiskUsageSnapshotStore: Sendable {
    public static let maximumSnapshotsPerRoot = 8

    private static let logger = Logger(subsystem: "com.macappupdater", category: "DiskUsageSnapshotStore")

    public let directory: URL

    public init(directory: URL = DiskUsageSnapshotStore.defaultDirectory) {
        self.directory = directory
    }

    public static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacAppUpdater/DiskUsageSnapshots", isDirectory: true)
    }

    /// Saved snapshots of `rootPath`, oldest first; empty when none or unreadable.
    public func history(for rootPath: String) -> [DiskUsageSnapshot] {
        let url = fileURL(for: rootPath)
        guard let data = try? Data(contentsOf: url) else { return [] }
        do {
            return try JSONDecoder.snapshots.decode([DiskUsageSnapshot].self, from: data)
        } catch {
            Self.logger.error("Unreadable disk usage snapshots; starting over: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// Appends `snapshot` to its root's history, keeping the newest `maximumSnapshotsPerRoot`.
    public func save(_ snapshot: DiskUsageSnapshot) {
        let kept = (history(for: snapshot.rootPath) + [snapshot])
            .sorted { $0.takenAt < $1.takenAt }
            .suffix(Self.maximumSnapshotsPerRoot)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.snapshots.encode(Array(kept))
            try data.write(to: fileURL(for: snapshot.rootPath), options: .atomic)
        } catch {
            Self.logger.error("Saving a disk usage snapshot failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Loads the baseline, compares it with `tree`, then records `tree`. Nil when there is no earlier snapshot.
    public func recordScan(_ tree: DiskUsageNode, at date: Date = Date()) -> DiskUsageChanges? {
        let baseline = DiskUsageChangeDetector.baseline(in: history(for: tree.id), now: date)
        let changes = baseline.map { DiskUsageChangeDetector.changes(from: $0, to: tree) }
        save(DiskUsageSnapshot(tree: tree, takenAt: date))
        return changes
    }

    /// One file per root, named by a hash of its path so any path maps to a safe file name.
    private func fileURL(for rootPath: String) -> URL {
        let digest = SHA256.hash(data: Data(rootPath.utf8))
        let name = digest.prefix(12).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("\(name).json")
    }
}

private extension JSONEncoder {
    static var snapshots: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

private extension JSONDecoder {
    static var snapshots: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
