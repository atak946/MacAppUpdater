import Foundation
import MonitorCore

/// Made-up machine for the System and Processes screenshots, mirroring docs/ideas/ui-redesign/pages/system.html
/// and processes.html: a 10-core (6P + 4E), 16 GB MacBook Pro running the demo apps plus macOS services.
/// Values follow smooth deterministic curves, never the host. The process table is in DemoProcessesFixtures.swift.
enum DemoMonitorFixtures {
    static let coreCount = 10
    static let memoryTotal: UInt64 = 16 * gibibyte
    static let diskTotal: Int64 = 494_000_000_000
    static let diskAvailable: Int64 = 158_000_000_000
    static let uptime: TimeInterval = 6 * 86_400 + 4 * 3600 + 20 * 60
    static let userID: UInt32 = 501
    /// The battery came off the charger 2 h 49 min before the shot ("Since 09:12" at 12:01).
    static let onBatteryFor: TimeInterval = 2 * 3600 + 49 * 60

    /// Ticks recorded before the first shot, so every chart is full.
    static let warmUpTicks = 120

    private static let gibibyte: UInt64 = 1_073_741_824
    /// `LIVE.cores` of the demo: one hot performance core, the rest calm.
    private static let coreBase: [Double] = [0.38, 0.26, 0.72, 0.14, 0.09, 0.18, 0.06, 0.11, 0.04, 0.07]

    /// Smooth, repeatable wobble in -1...1 for tick `tick` and series `seed`.
    static func wave(_ tick: Int, seed: Double) -> Double {
        let t = Double(tick)
        return 0.6 * sin(t / 7.3 + seed) + 0.3 * sin(t / 2.9 + seed * 2.1) + 0.1 * sin(t * 1.7 + seed * 5.3)
    }

    static func systemSnapshot(tick: Int, now: Date) -> SystemSnapshot {
        let cpu = 0.17 + 0.06 * wave(tick, seed: 0.4)
        let used = UInt64(Double(memoryTotal) * (0.70 + 0.01 * wave(tick, seed: 2.2)))
        let compressed = UInt64(2.3 * Double(gibibyte))
        let wired = UInt64(2.4 * Double(gibibyte))
        let perCore = coreBase.enumerated().map { core, base in
            min(1, max(0.02, base + 0.03 * wave(tick, seed: Double(core) * 0.9)))
        }
        return SystemSnapshot(
            timestamp: now,
            cpuUsage: cpu,
            perCoreUsage: perCore,
            memory: MemoryStats(
                totalBytes: memoryTotal, usedBytes: used, appBytes: used - compressed - wired, wiredBytes: wired,
                compressedBytes: compressed, swapUsedBytes: 0, pressure: .normal
            ),
            disk: DiskStats(totalBytes: diskTotal, availableBytes: diskAvailable),
            network: NetworkThroughput(
                bytesInPerSecond: max(50_000, 1_700_000 + 700_000 * wave(tick, seed: 1.1)),
                bytesOutPerSecond: max(10_000, 150_000 + 60_000 * wave(tick, seed: 3.7))
            ),
            battery: BatteryStats(level: 0.82, isCharging: false, isPluggedIn: false, cycleCount: 214, health: 0.91,
                                  minutesRemaining: 372, powerSourceSince: now.addingTimeInterval(-onBatteryFor)),
            thermal: .nominal,
            uptime: uptime,
            cpuUserUsage: cpu * 0.62,
            cpuSystemUsage: cpu * 0.38,
            diskIO: DiskThroughput(
                readBytesPerSecond: max(0, 12_400_000 + 1_500_000 * wave(tick, seed: 5.1)),
                writeBytesPerSecond: max(0, 3_100_000 + 500_000 * wave(tick, seed: 6.3))
            ),
            // The live app cannot read the Wi-Fi name without Location access, so neither does the demo.
            networkInterface: NetworkInterfaceInfo(bsdName: "en0", kind: .wifi, displayName: "Wi-Fi")
        )
    }

    // MARK: Usage history

    /// A stretch of sustained CPU, in minutes before the shot.
    struct BusyStretch: Sendable {
        let fromMinutesAgo: Int
        let toMinutesAgo: Int
        let cpu: Double

        func contains(minutesAgo: Int) -> Bool { minutesAgo >= toMinutesAgo && minutesAgo < fromMinutesAgo }
    }

    struct UsageApp: Sendable {
        let bundleID: String
        let name: String
        /// Base CPU while the Mac is in use; averages over 24 hours come out at the demo's figures.
        let cpu: Double
        let megabytes: Double
        let topProcess: String
        var busyStretch: BusyStretch?
    }

    /// The demo's "Last 24 hours": Chrome 18.4% (94% for 38 minutes, ended 25 minutes ago), Parallels 12.6%
    /// (118% for 1 h 12 min, ended 3 h 21 min ago), VS Code 8.9%, Spotify 2.1%, Notion 1.8%.
    static let usageApps: [UsageApp] = [
        UsageApp(bundleID: "com.google.Chrome", name: "Google Chrome", cpu: 21.7, megabytes: 3_195,
                 topProcess: "Google Chrome Helper (Renderer)",
                 busyStretch: BusyStretch(fromMinutesAgo: 63, toMinutesAgo: 25, cpu: 94)),
        UsageApp(bundleID: "com.parallels.desktop.console", name: "Parallels Desktop", cpu: 9.4, megabytes: 4_731,
                 topProcess: "prl_vm_app", busyStretch: BusyStretch(fromMinutesAgo: 273, toMinutesAgo: 201, cpu: 118)),
        UsageApp(bundleID: "com.microsoft.VSCode", name: "Visual Studio Code", cpu: 11.8, megabytes: 1_925,
                 topProcess: "Code Helper (Plugin)"),
        UsageApp(bundleID: "com.spotify.client", name: "Spotify", cpu: 2.8, megabytes: 462, topProcess: "Spotify"),
        UsageApp(bundleID: "notion.id", name: "Notion", cpu: 2.4, megabytes: 790, topProcess: "Notion Helper (Renderer)"),
    ]
}

// MARK: - System page

extension DemoMonitorFixtures {
    /// The System page summary names this Mac instead of the host: 6 performance + 4 efficiency cores,
    /// matching `coreCount`.
    static let hardware = SystemHardwareInfo(
        modelName: "MacBook Pro", chipName: "Apple M2 Pro", performanceCores: 6, efficiencyCores: 4
    )
}

/// Records the sustained-CPU notifications without posting any, so the callout can say "you were notified".
struct DemoUsageNotifier: SustainedUsageNotifying {
    func notifySustainedUsage(_ hog: SustainedHog) async {}
}
