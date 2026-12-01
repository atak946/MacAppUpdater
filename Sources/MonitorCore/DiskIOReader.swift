import Foundation
import IOKit
import os

/// Cumulative bytes read and written, summed over every `IOBlockStorageDriver` (internal SSD,
/// external drives and mounted disk images).
struct DiskIOCounters: Sendable, Hashable {
    var bytesRead: UInt64
    var bytesWritten: UInt64
}

/// Reads the block storage drivers' "Statistics" dictionaries from the IORegistry.
enum DiskIOReader {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "DiskIOReader")
    private static let statisticsKey = "Statistics"
    private static let bytesReadKey = "Bytes (Read)"
    private static let bytesWrittenKey = "Bytes (Write)"

    /// Nil when no driver reports statistics.
    static func counters() -> DiskIOCounters? {
        var iterator: io_iterator_t = 0
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator)
        guard result == KERN_SUCCESS else {
            logger.error("IOBlockStorageDriver lookup failed: \(result)")
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var totals = DiskIOCounters(bytesRead: 0, bytesWritten: 0)
        var found = false
        var service = IOIteratorNext(iterator)
        while service != IO_OBJECT_NULL {
            if let stats = statistics(of: service) {
                found = true
                totals.bytesRead &+= value(stats[bytesReadKey])
                totals.bytesWritten &+= value(stats[bytesWrittenKey])
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return found ? totals : nil
    }

    private static func statistics(of service: io_object_t) -> [String: Any]? {
        IORegistryEntryCreateCFProperty(service, statisticsKey as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? [String: Any]
    }

    private static func value(_ raw: Any?) -> UInt64 {
        (raw as? NSNumber)?.uint64Value ?? 0
    }
}

/// Pure throughput math between two disk counter reads.
enum DiskIOMath {
    /// Nil without a previous read or a positive interval; a counter that went backwards (a drive was
    /// ejected) reads as 0 for that direction.
    static func throughput(previous: DiskIOCounters?, current: DiskIOCounters?, elapsed: TimeInterval) -> DiskThroughput? {
        guard let previous, let current, elapsed > 0 else { return nil }
        func rate(_ old: UInt64, _ new: UInt64) -> Double { new >= old ? Double(new - old) / elapsed : 0 }
        return DiskThroughput(
            readBytesPerSecond: rate(previous.bytesRead, current.bytesRead),
            writeBytesPerSecond: rate(previous.bytesWritten, current.bytesWritten)
        )
    }
}
