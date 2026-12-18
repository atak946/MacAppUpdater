import Foundation
import os

/// Pure parsing for Time Machine local snapshots (`tmutil listlocalsnapshots /`).
public enum LocalSnapshotParser {
    public static let urlScheme = "x-macappupdater-tmutil"
    static let namePrefix = "com.apple.TimeMachine."
    static let nameSuffix = ".local"

    /// Snapshot names such as `com.apple.TimeMachine.2026-12-17-101500.local`; header and other lines are skipped.
    public static func snapshotNames(from output: String) -> [String] {
        output.split(whereSeparator: \.isNewline).compactMap { rawLine in
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            return datePart(ofSnapshot: line) == nil ? nil : line
        }
    }

    /// `2026-12-17-101500` from a snapshot name; nil for anything else.
    public static func datePart(ofSnapshot name: String) -> String? {
        guard name.hasPrefix(namePrefix), name.hasSuffix(nameSuffix) else { return nil }
        let date = String(name.dropFirst(namePrefix.count).dropLast(nameSuffix.count))
        return isValidDate(date) ? date : nil
    }

    /// The `YYYY-MM-DD-HHMMSS` form `tmutil deletelocalsnapshots` takes: digits and dashes only.
    public static func isValidDate(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [4, 2, 2, 6] else { return false }
        return parts.allSatisfy { $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }

    /// "Snapshot 2026-12-17 10:15".
    public static func displayName(forDate date: String) -> String {
        let parts = date.split(separator: "-").map(String.init)
        guard parts.count == 4, parts[3].count == 6 else { return "Snapshot \(date)" }
        let time = parts[3]
        return "Snapshot \(parts[0])-\(parts[1])-\(parts[2]) \(time.prefix(2)):\(time.dropFirst(2).prefix(2))"
    }

    /// The snapshot's creation time (`tmutil` dates are local time).
    public static func creationDate(fromDate date: String, timeZone: TimeZone = .current) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter.date(from: date)
    }

    public static func url(forSnapshot name: String) -> URL? {
        URL(string: "\(urlScheme):/\(name)")
    }

    /// The `tmutil` date of an item whose URL is exactly `x-macappupdater-tmutil:/<snapshot name>`.
    public static func datePart(of item: CleanupItem) -> String? {
        guard item.category == .localSnapshots, item.url.scheme == urlScheme else { return nil }
        let name = item.url.path.hasPrefix("/") ? String(item.url.path.dropFirst()) : item.url.path
        return datePart(ofSnapshot: name)
    }

    /// Best-effort size per snapshot. macOS reports no per-snapshot size, so the volume's purgeable
    /// space (important-usage capacity minus plain available capacity) is split evenly; at least 1 byte.
    public static func estimatedSizePerSnapshot(purgeableBytes: Int64, snapshotCount: Int) -> Int64 {
        guard snapshotCount > 0 else { return 0 }
        return max(1, max(0, purgeableBytes) / Int64(snapshotCount))
    }
}

/// Lists Time Machine local snapshots of the startup volume.
public struct LiveLocalSnapshotPrefetcher: CleanupPrefetching {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "LocalSnapshotPrefetcher")
    static let tmutil = "/usr/bin/tmutil"
    public static let defaultTimeout: Duration = .seconds(30)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = LiveLocalSnapshotPrefetcher.defaultTimeout
    ) {
        self.runner = runner
        self.timeout = timeout
    }

    public func items() async throws -> [CleanupItem] {
        guard FileManager.default.isExecutableFile(atPath: Self.tmutil) else { return [] }
        let names = try await Self.snapshotNames(runner: runner, timeout: timeout)
        let size = LocalSnapshotParser.estimatedSizePerSnapshot(
            purgeableBytes: Self.purgeableBytes(), snapshotCount: names.count
        )
        let items = names.compactMap { name -> CleanupItem? in
            guard let date = LocalSnapshotParser.datePart(ofSnapshot: name),
                  let url = LocalSnapshotParser.url(forSnapshot: name) else { return nil }
            return CleanupItem(
                url: url, category: .localSnapshots, displayName: LocalSnapshotParser.displayName(forDate: date),
                sizeInBytes: size, lastModified: LocalSnapshotParser.creationDate(fromDate: date)
            )
        }
        Self.logger.info("Time Machine: \(items.count) local snapshots, ~\(size) bytes each (estimated)")
        return items
    }

    static func snapshotNames(runner: any HomebrewCommandRunning, timeout: Duration) async throws -> [String] {
        let command = ToolCommand(toolName: "tmutil", executable: tmutil, runner: runner)
        return LocalSnapshotParser.snapshotNames(from: try await command.runChecked(["listlocalsnapshots", "/"], timeout: timeout))
    }

    /// Purgeable space of the startup volume; 0 when the capacities are unreadable.
    static func purgeableBytes() -> Int64 {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let important = values.volumeAvailableCapacityForImportantUsage,
              let available = values.volumeAvailableCapacity else { return 0 }
        return max(0, important - Int64(available))
    }
}
