import Foundation

/// Samples whole-machine state. Holds the previous CPU and network counters for delta values.
public actor LiveSystemSampler: SystemSampling {
    private var previousTicks: [CPUCoreTicks] = []
    private var previousNetwork: NetworkCounters?
    private var previousNetworkTime: UInt64 = 0
    /// Free space comes from the CacheDelete daemon (an XPC round trip) and changes slowly.
    private var cachedDisk: (stats: DiskStats, readAt: UInt64)?
    private let diskInterval: UInt64
    private var previousDiskIO: DiskIOCounters?
    private var previousDiskIOTime: UInt64 = 0
    /// The default route changes rarely; reading it costs a dynamic store session.
    private var cachedInterface: (info: NetworkInterfaceInfo?, readAt: UInt64)?
    private let interfaceInterval: UInt64 = 10 * 1_000_000_000
    private var powerSource = PowerSourceTracker()

    /// - Parameter diskInterval: Seconds between disk capacity reads.
    public init(diskInterval: TimeInterval = 30) {
        self.diskInterval = UInt64(max(0, diskInterval) * 1_000_000_000)
    }

    public func sample() async -> SystemSnapshot {
        let cpu = sampleCPU()
        return SystemSnapshot(
            timestamp: Date(),
            cpuUsage: cpu.total,
            perCoreUsage: cpu.perCore,
            memory: MemoryMath.stats(from: SystemReaders.memoryCounts()),
            disk: sampleDisk(),
            network: sampleNetwork(),
            battery: sampleBattery(),
            thermal: SystemReaders.thermalLevel(ProcessInfo.processInfo.thermalState),
            uptime: ProcessInfo.processInfo.systemUptime,
            cpuUserUsage: cpu.user,
            cpuSystemUsage: cpu.system,
            diskIO: sampleDiskIO(),
            networkInterface: sampleInterface()
        )
    }

    // MARK: - Deltas

    private func sampleCPU() -> CPUUsageMath.Usage {
        let ticks = SystemReaders.cpuTicks()
        let usage = CPUUsageMath.usage(previous: previousTicks, current: ticks)
        previousTicks = ticks
        return usage
    }

    private func sampleDisk() -> DiskStats {
        let now = DispatchTime.now().uptimeNanoseconds
        if let cachedDisk, now &- cachedDisk.readAt < diskInterval { return cachedDisk.stats }
        let stats = SystemReaders.diskStats()
        cachedDisk = (stats, now)
        return stats
    }

    private func sampleNetwork() -> NetworkThroughput {
        let now = DispatchTime.now().uptimeNanoseconds
        let counters = SystemReaders.networkCounters()
        let elapsed = TimeInterval(now &- previousNetworkTime) / 1_000_000_000
        let throughput = NetworkMath.throughput(previous: previousNetwork, current: counters, elapsed: elapsed)
        previousNetwork = counters
        previousNetworkTime = now
        return throughput
    }

    private func sampleDiskIO() -> DiskThroughput? {
        let now = DispatchTime.now().uptimeNanoseconds
        let counters = DiskIOReader.counters()
        let elapsed = TimeInterval(now &- previousDiskIOTime) / 1_000_000_000
        let throughput = DiskIOMath.throughput(previous: previousDiskIO, current: counters, elapsed: elapsed)
        previousDiskIO = counters
        previousDiskIOTime = now
        return throughput
    }

    private func sampleInterface() -> NetworkInterfaceInfo? {
        let now = DispatchTime.now().uptimeNanoseconds
        if let cachedInterface, now &- cachedInterface.readAt < interfaceInterval { return cachedInterface.info }
        let info = NetworkInterfaceReader.primary()
        cachedInterface = (info, now)
        return info
    }

    private func sampleBattery() -> BatteryStats? {
        guard let battery = BatteryReader.read() else { return nil }
        let since = powerSource.update(isPluggedIn: battery.isPluggedIn, now: Date(), uptime: DispatchTime.now().uptimeNanoseconds)
        return battery.with(powerSourceSince: since)
    }
}

/// Remembers when the power source last changed. IOKit has no timestamp for it, so a switch is only
/// dated when two reads close together saw it; a switch while nobody sampled stays unknown.
struct PowerSourceTracker: Sendable {
    /// Longest gap between reads for a switch to be dated.
    static let maxGap: UInt64 = 15 * 1_000_000_000

    private var lastPluggedIn: Bool?
    private var lastReadAt: UInt64 = 0
    private(set) var since: Date?

    mutating func update(isPluggedIn: Bool, now: Date, uptime: UInt64) -> Date? {
        if let lastPluggedIn, lastPluggedIn != isPluggedIn {
            since = uptime &- lastReadAt <= Self.maxGap ? now : nil
        }
        lastPluggedIn = isPluggedIn
        lastReadAt = uptime
        return since
    }
}
