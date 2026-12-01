import Foundation

/// Name, size and free space of the startup volume, read on demand (cheap resource values).
struct VolumeCapacity: Equatable {
    let name: String
    let totalBytes: Int64
    let availableBytes: Int64

    var usedFraction: Double {
        totalBytes > 0 ? Double(totalBytes - availableBytes) / Double(totalBytes) : 0
    }

    /// Render-only: the demo's disk, so screenshots never show the host's volume.
    nonisolated(unsafe) static var override: VolumeCapacity?

    static func startupVolume() -> VolumeCapacity? {
        if let override { return override }
        let url = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]
        guard let values = try? url.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return VolumeCapacity(
            name: values.volumeLocalizedName ?? "Macintosh HD",
            totalBytes: Int64(total),
            availableBytes: available
        )
    }
}
