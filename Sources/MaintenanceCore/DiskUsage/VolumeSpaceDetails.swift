import Foundation
import os

/// The numbers behind "available" on a volume: total, free right now, and available once macOS
/// frees purgeable space (iCloud-optimized files, caches, Time Machine local snapshots).
public struct VolumeSpaceDetails: Sendable, Hashable {
    public let totalBytes: Int64
    /// Free right now (`volumeAvailableCapacityKey`).
    public let freeBytes: Int64
    /// Free once purgeable space is reclaimed (`volumeAvailableCapacityForImportantUsageKey`).
    public let availableBytes: Int64
    /// Time Machine local snapshots on the volume; nil when `tmutil` could not tell.
    public let localSnapshotCount: Int?

    public init(totalBytes: Int64, freeBytes: Int64, availableBytes: Int64, localSnapshotCount: Int?) {
        self.totalBytes = totalBytes
        self.freeBytes = freeBytes
        self.availableBytes = availableBytes
        self.localSnapshotCount = localSnapshotCount
    }

    public var usedBytes: Int64 { max(0, totalBytes - availableBytes) }
    /// Space macOS can free on demand.
    public var purgeableBytes: Int64 { max(0, availableBytes - freeBytes) }

    /// Reads the volume at `url` and counts its local snapshots. Blocking; call off the main actor.
    public static func read(volume url: URL = URL(fileURLWithPath: "/")) async -> VolumeSpaceDetails? {
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]
        guard let values = try? url.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        let snapshots = await LocalSnapshotCounter.count(volume: url.path)
        return VolumeSpaceDetails(
            totalBytes: Int64(total), freeBytes: Int64(free), availableBytes: available, localSnapshotCount: snapshots
        )
    }
}

/// Counts Time Machine local snapshots with `tmutil listlocalsnapshots <volume>`, killed after a timeout.
enum LocalSnapshotCounter {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "LocalSnapshotCounter")
    private static let tmutil = URL(fileURLWithPath: "/usr/bin/tmutil")
    private static let timeout: TimeInterval = 5

    /// Wraps the non-Sendable `Process` so the timeout closure can reach it.
    private final class ProcessBox: @unchecked Sendable {
        let process = Process()
    }

    /// Nil when `tmutil` is missing, fails, times out, or prints nothing recognizable.
    static func count(volume: String) async -> Int? {
        let box = ProcessBox()
        let pipe = Pipe()
        box.process.executableURL = tmutil
        box.process.arguments = ["listlocalsnapshots", volume]
        box.process.standardOutput = pipe
        box.process.standardError = FileHandle.nullDevice
        do {
            try box.process.run()
        } catch {
            logger.error("tmutil failed to start: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
            guard box.process.isRunning else { return }
            logger.warning("tmutil timed out; terminating")
            box.process.terminate()
        }
        let handle = pipe.fileHandleForReading
        let output: (String, Int32) = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let data = handle.readDataToEndOfFile()
                box.process.waitUntilExit()
                continuation.resume(returning: (String(decoding: data, as: UTF8.self), box.process.terminationStatus))
            }
        }
        guard output.1 == 0 else { return nil }
        return parse(output.0)
    }

    /// "Snapshots for disk /:" followed by one `com.apple.TimeMachine.<date>.local` line per snapshot.
    static func parse(_ output: String) -> Int? {
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.contains(where: { $0.hasPrefix("Snapshots for") }) else { return nil }
        return lines.filter { $0.hasPrefix("com.apple.") }.count
    }
}
