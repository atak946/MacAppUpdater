import Foundation
import MonitorCore

/// The process table of docs/ideas/ui-redesign/pages/processes.html: 12 apps, 6 background tools and
/// 9 macOS services. CPU is percent of one core, memory MB, network KB/s.
extension DemoMonitorFixtures {
    struct Process: Sendable {
        let pid: Int32
        let name: String
        /// Demo app the process belongs to (its bundle id), nil for standalone processes.
        let appBundleID: String?
        let cpu: Double
        let megabytes: Double
        let threads: Int
        var kind: ProcessKind = .user
        var userID: UInt32 = DemoMonitorFixtures.userID
        var parent: Int32 = 1
        /// KB/s in and out; nil while the process is quiet.
        var networkKB: NetworkKB?
        var ports: [UInt16] = []
        var udpPorts: [UInt16] = []
        /// The app's own executable (`Contents/MacOS`) rather than a helper bundle.
        var isMain = true
        var startedAgo: TimeInterval = 3 * 3600
    }

    struct NetworkKB: Sendable {
        let received: Double
        let sent: Double
    }

    /// One member of an app: pid, name, CPU, MB, network and threads.
    typealias Member = (pid: Int32, name: String, cpu: Double, megabytes: Double, network: NetworkKB?, threads: Int)

    /// Where an app lives when the demo library has no bundle for it; the icon then falls back to the
    /// generic app icon, but helpers still group under the app.
    static let appPaths: [String: String] = [
        "com.google.Chrome": "/Applications/Google Chrome.app",
        "com.microsoft.VSCode": "/Applications/Visual Studio Code.app",
        "com.parallels.desktop.console": "/Applications/Parallels Desktop.app",
        "com.postmanlabs.mac": "/Applications/Postman.app",
        "notion.id": "/Applications/Notion.app",
        "com.spotify.client": "/Applications/Spotify.app",
        "dev.warp.Warp-Stable": "/Applications/Warp.app",
        "com.macappupdater.AppUpdater": "/Applications/App Updater.app",
        "com.raycast.macos": "/Applications/Raycast.app",
        "com.apple.finder": "/System/Library/CoreServices/Finder.app",
        "com.microsoft.Word": "/Applications/Microsoft Word.app",
        "com.bitwarden.desktop": "/Applications/Bitwarden.app",
    ]

    private static func net(_ received: Double, _ sent: Double) -> NetworkKB { NetworkKB(received: received, sent: sent) }

    /// An app's processes; the first member is the main executable, the rest are its helpers.
    private static func app(_ bundleID: String, startedAgo: TimeInterval, ports: [Int32: [UInt16]] = [:],
                            _ members: [Member]) -> [Process] {
        let mainPID = members.first?.pid ?? 1
        return members.enumerated().map { index, member in
            Process(
                pid: member.pid, name: member.name, appBundleID: bundleID, cpu: member.cpu, megabytes: member.megabytes,
                threads: member.threads, parent: index == 0 ? 1 : mainPID, networkKB: member.network,
                ports: ports[member.pid] ?? [], isMain: index == 0, startedAgo: startedAgo
            )
        }
    }

    static let processes: [Process] = appProcesses + backgroundProcesses + systemProcesses

    private static let appProcesses: [Process] = [
        app("com.google.Chrome", startedAgo: 2 * 86_400 + 2 * 3600, [
            (812, "Google Chrome", 3.1, 412, net(60, 12), 48),
            (2410, "Google Chrome Helper (Renderer)", 8.9, 610, net(1420, 140), 22),
            (2418, "Google Chrome Helper (GPU)", 4.8, 380, nil, 18),
            (2433, "Google Chrome Helper (Renderer)", 2.6, 340, net(310, 40), 21),
            (2440, "Google Chrome Helper", 1.2, 96, net(110, 18), 14),
            (2456, "Google Chrome Helper (Renderer)", 0.9, 288, nil, 20),
            (2471, "Google Chrome Helper (Renderer)", 0.4, 214, nil, 19),
            (2480, "Google Chrome Helper (Plugin)", 0.3, 120, nil, 12),
            (2502, "Google Chrome Helper (Renderer)", 0.2, 140, nil, 18),
            (2519, "Google Chrome Helper (Renderer)", 0.1, 96, nil, 17),
            (2533, "Google Chrome Helper (Renderer)", 0.1, 88, nil, 17),
            (2540, "Google Chrome Helper", 0.0, 42, nil, 9),
            (2551, "Google Chrome Helper (Renderer)", 0.0, 46, nil, 16),
            (2560, "Google Chrome Helper (Renderer)", 0.0, 32, nil, 16),
        ]),
        app("com.microsoft.VSCode", startedAgo: 3 * 3600 + 27 * 60, ports: [4471: [5173, 5174], 1218: [9229]], [
            (1204, "Electron", 2.1, 310, nil, 44),
            (1218, "Code Helper (Plugin)", 4.2, 520, net(22, 6), 31),
            (1215, "Code Helper (Renderer)", 1.8, 402, nil, 26),
            (4471, "node (vite)", 0.9, 148, net(14, 6), 13),
            (1212, "Code Helper (GPU)", 0.5, 96, nil, 15),
            (1230, "Code Helper", 0.2, 64, nil, 12),
            (1236, "Code Helper (Plugin)", 0.1, 58, nil, 18),
            (1241, "Code Helper", 0.0, 22, nil, 9),
            (1249, "Code Helper", 0.0, 18, nil, 9),
            (1257, "Code Helper (Plugin)", 0.0, 12, nil, 11),
            (1263, "Code Helper", 0.0, 9, nil, 8),
        ]),
        app("com.parallels.desktop.console", startedAgo: 4 * 3600 + 38 * 60, [
            (2210, "prl_client_app", 0.6, 142, nil, 22),
            (2231, "prl_vm_app", 5.6, 4210, net(12, 4), 58),
            (2224, "prl_naptd", 0.2, 38, nil, 8),
            (2228, "prl_disp_service", 0.0, 23, nil, 8),
        ]),
        app("com.postmanlabs.mac", startedAgo: 2 * 3600 + 56 * 60, ports: [1890: [10533]], [
            (1890, "Postman", 1.9, 310, net(6, 2), 38),
            (1902, "Postman Helper (Renderer)", 1.6, 402, nil, 30),
            (1899, "Postman Helper (GPU)", 0.5, 120, nil, 18),
            (1911, "Postman Helper", 0.2, 82, nil, 22),
            (1915, "Postman Helper", 0.0, 40, nil, 20),
            (1920, "Postman Helper (Plugin)", 0.0, 26, nil, 20),
        ]),
        app("notion.id", startedAgo: 3 * 3600 + 5 * 60, [
            (1544, "Notion", 1.4, 260, net(22, 4), 38),
            (1551, "Notion Helper (Renderer)", 1.1, 310, nil, 30),
            (1549, "Notion Helper (GPU)", 0.4, 90, nil, 18),
            (1556, "Notion Helper", 0.2, 40, nil, 16),
            (1560, "Notion Helper (Renderer)", 0.0, 20, nil, 16),
        ]),
        app("com.spotify.client", startedAgo: 3 * 3600 + 40 * 60, [
            (1610, "Spotify", 1.6, 250, net(320, 14), 52),
            (1618, "Spotify Helper (Renderer)", 0.5, 90, nil, 18),
            (1615, "Spotify Helper (GPU)", 0.3, 50, nil, 12),
            (1622, "Spotify Helper", 0.0, 20, nil, 10),
        ]),
        app("dev.warp.Warp-Stable", startedAgo: 3 * 3600 + 50 * 60, [
            (1720, "Warp", 1.5, 300, nil, 40),
            (1726, "Warp Helper (Renderer)", 0.3, 60, nil, 14),
            (1729, "Warp Helper", 0.1, 20, nil, 10),
        ]),
        app("com.macappupdater.AppUpdater", startedAgo: 2 * 86_400 + 2 * 3600, [
            (960, "App Updater", 1.1, 120, net(2, 1), 18),
        ]),
        app("com.raycast.macos", startedAgo: 2 * 86_400 + 2 * 3600, [
            (1033, "Raycast", 0.6, 170, nil, 26),
            (1041, "Raycast Helper", 0.2, 40, nil, 8),
        ]),
        app("com.apple.finder", startedAgo: 6 * 86_400 + 4 * 3600, [
            (512, "Finder", 0.4, 160, nil, 12),
        ]),
        app("com.microsoft.Word", startedAgo: 1 * 3600 + 15 * 60, [
            (2602, "Microsoft Word", 0.3, 560, nil, 33),
            (2611, "Microsoft Word Helper", 0.0, 50, nil, 4),
            (2614, "Microsoft Word Helper (Renderer)", 0.0, 30, nil, 4),
        ]),
        app("com.bitwarden.desktop", startedAgo: 2 * 86_400 + 2 * 3600, [
            (1802, "Bitwarden", 0.1, 90, nil, 20),
            (1810, "Bitwarden Helper (Renderer)", 0.1, 60, nil, 12),
            (1806, "Bitwarden Helper (GPU)", 0.0, 30, nil, 8),
            (1813, "Bitwarden Helper", 0.0, 10, nil, 6),
        ]),
    ].flatMap { $0 }

    private static let backgroundProcesses: [Process] = [
        Process(pid: 4412, name: "node", appBundleID: nil, cpu: 3.6, megabytes: 310, threads: 11, parent: 1720,
                networkKB: net(48, 120), ports: [3000], startedAgo: 2 * 3600 + 10 * 60),
        Process(pid: 690, name: "com.docker.backend", appBundleID: nil, cpu: 1.2, megabytes: 1_100, threads: 54,
                networkKB: net(3, 1), ports: [2375], startedAgo: 6 * 86_400),
        Process(pid: 688, name: "ollama", appBundleID: nil, cpu: 0.1, megabytes: 1_240, threads: 22, ports: [11434],
                startedAgo: 6 * 86_400),
        Process(pid: 702, name: "postgres", appBundleID: nil, cpu: 0.4, megabytes: 96, threads: 7, ports: [5432],
                startedAgo: 6 * 86_400),
        Process(pid: 3301, name: "GoogleUpdater", appBundleID: nil, cpu: 0.0, megabytes: 18, threads: 6, startedAgo: 1800),
        Process(pid: 977, name: "ssh-agent", appBundleID: nil, cpu: 0.0, megabytes: 4, threads: 2, startedAgo: 6 * 86_400),
    ]

    private static let systemProcesses: [Process] = [
        Process(pid: 0, name: "kernel_task", appBundleID: nil, cpu: 3.1, megabytes: 2_150, threads: 612, kind: .critical,
                userID: 0, parent: 0, startedAgo: uptime),
        Process(pid: 391, name: "WindowServer", appBundleID: nil, cpu: 2.6, megabytes: 410, threads: 24, kind: .critical,
                userID: 88, startedAgo: uptime),
        Process(pid: 1, name: "launchd", appBundleID: nil, cpu: 0.1, megabytes: 22, threads: 5, kind: .critical,
                userID: 0, parent: 0, startedAgo: uptime),
        Process(pid: 418, name: "mds_stores", appBundleID: nil, cpu: 1.4, megabytes: 180, threads: 9, kind: .system,
                userID: 0, startedAgo: uptime),
        Process(pid: 402, name: "coreaudiod", appBundleID: nil, cpu: 0.6, megabytes: 28, threads: 11, kind: .system,
                userID: 202, startedAgo: uptime),
        Process(pid: 331, name: "mDNSResponder", appBundleID: nil, cpu: 0.1, megabytes: 12, threads: 6, kind: .system,
                userID: 65, networkKB: net(1, 1), udpPorts: [5353], startedAgo: uptime),
        Process(pid: 588, name: "rapportd", appBundleID: nil, cpu: 0.1, megabytes: 18, threads: 4, kind: .system,
                ports: [49152], startedAgo: uptime),
        Process(pid: 344, name: "bluetoothd", appBundleID: nil, cpu: 0.2, megabytes: 14, threads: 7, kind: .system,
                userID: 0, startedAgo: uptime),
        Process(pid: 601, name: "sharingd", appBundleID: nil, cpu: 0.0, megabytes: 30, threads: 8, kind: .system,
                startedAgo: uptime),
    ]

    /// The bundle a process belongs to: the demo library's copy when there is one, else the app's usual path.
    static func bundleURL(for process: Process, library: [String: URL]) -> URL? {
        guard let bundleID = process.appBundleID else { return nil }
        if let url = library[bundleID] { return url }
        return appPaths[bundleID].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    /// `Contents/MacOS/<name>` for the main executable, a nested helper app for the rest.
    static func executablePath(for process: Process, bundleURL: URL?) -> String {
        guard let bundleURL else { return "/usr/bin/\(process.name)" }
        if process.isMain { return bundleURL.appendingPathComponent("Contents/MacOS/\(process.name)").path }
        return bundleURL
            .appendingPathComponent("Contents/Frameworks/\(process.name).app/Contents/MacOS/\(process.name)").path
    }
}
