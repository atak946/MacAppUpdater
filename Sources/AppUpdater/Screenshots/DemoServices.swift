import AppUpdaterCore
import Foundation
import MaintenanceCore
import MonitorCore
import os

/// Throwaway defaults suite and temporary folder for one render run; both are removed afterwards.
@MainActor
final class DemoEnvironment {
    let defaults: UserDefaults
    let directory: URL
    private let suiteName: String
    private let logger = Logger(subsystem: "com.macappupdater", category: "Screenshots")

    init() throws {
        let token = UUID().uuidString
        suiteName = "com.macappupdater.screenshots.\(token)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { throw DemoError.defaultsUnavailable }
        self.defaults = defaults
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacAppUpdaterScreenshots-\(token)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func subdirectory(_ name: String) -> URL {
        directory.appendingPathComponent(name, isDirectory: true)
    }

    func cleanUp() {
        defaults.removePersistentDomain(forName: suiteName)
        // Flush first, or cfprefsd recreates the plist after it was removed.
        CFPreferencesAppSynchronize(suiteName as CFString)
        let plist = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(suiteName).plist")
        try? FileManager.default.removeItem(at: plist)
        do {
            try FileManager.default.removeItem(at: directory)
        } catch {
            logger.error("Could not remove the screenshot sandbox: \(error.localizedDescription, privacy: .public)")
        }
    }

    enum DemoError: Error {
        case defaultsUnavailable
    }
}

// MARK: - Updates

struct DemoScanner: AppScanning {
    let apps: [InstalledApp]
    func scan() async throws -> [InstalledApp] { apps }
}

struct DemoChecker: UpdateChecking {
    let updates: [AvailableUpdate]

    func checkAll(_ apps: [InstalledApp]) async -> [AvailableUpdate] {
        await checkAllDetailed(apps).compactMap(\.update)
    }

    func checkAllDetailed(_ apps: [InstalledApp]) async -> [UpdateCheckResult] {
        apps.map { app in
            let id = app.bundleIdentifier
            if DemoFixtures.untrackedBundleIDs.contains(id) {
                return UpdateCheckResult(app: app, matchedSource: nil, update: nil)
            }
            if let failure = DemoFixtures.failedChecks[id] {
                return UpdateCheckResult(
                    app: app, matchedSource: failure.fallback, latestVersion: app.shortVersion,
                    update: nil, errors: failure.errors
                )
            }
            let update = updates.first { $0.app.bundleIdentifier == id }
            let source: UpdateSourceKind? = app.isFromAppStore
                ? .appStore
                : (update?.source ?? DemoFixtures.source(for: id))
            guard let source else { return UpdateCheckResult(app: app, matchedSource: nil, update: nil) }
            return UpdateCheckResult(
                app: app, matchedSource: source, latestVersion: update?.newVersion ?? app.shortVersion, update: update
            )
        }
    }
}

/// Nothing is ever downloaded or installed in screenshot mode.
struct DemoRefusingInstaller: UpdateDownloading, UpdateInstalling {
    struct Refused: Error {}
    func download(_ update: AvailableUpdate) async throws -> URL { throw Refused() }
    func install(_ update: AvailableUpdate, from packageURL: URL) async throws { throw Refused() }
}

struct DemoHelper: HelperStatusProviding {
    // Not installed, so package installs ask for the admin password (demo: Parallels in "Needs you").
    var status: HelperStatus { get async { .notRegistered } }
}

actor DemoHistory: UpdateHistoryRecording {
    private var stored: [UpdateHistoryEntry]
    init(_ entries: [UpdateHistoryEntry]) { stored = entries }
    func entries() -> [UpdateHistoryEntry] { stored }
    func record(_ entry: UpdateHistoryEntry) throws { stored.insert(entry, at: 0) }
    func clear() throws { stored = [] }
}

struct DemoFirstSeen: FirstSeenRecording {
    func record(_ updates: [AvailableUpdate]) async -> [String: ReleaseDate] {
        Dictionary(updates.compactMap { update in
            ReleaseDate.resolve(for: update, firstSeen: nil).map { (update.id, $0) }
        }) { first, _ in first }
    }

    func releaseDate(for update: AvailableUpdate) async -> ReleaseDate? {
        ReleaseDate.resolve(for: update, firstSeen: nil)
    }
}

struct DemoSizeProbe: DownloadSizeProbing {
    let sizes: [URL: Int64]
    func size(of url: URL) async -> Int64? { sizes[url] }
}

/// Microsoft AutoUpdate owns Word, so its update lands in "Needs you" (demo Applications "Managed").
struct DemoVendorDetector: VendorManagementDetecting {
    static let autoUpdateURL = URL(fileURLWithPath: "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app")

    func detect(_ app: InstalledApp) -> VendorManagement? {
        guard app.bundleIdentifier == "com.microsoft.Word" else { return nil }
        return VendorManagement(
            vendor: .microsoftAutoUpdate, updaterName: "Microsoft AutoUpdate", openTarget: .application(Self.autoUpdateURL)
        )
    }
}

/// Word is open (the demo's "2 documents open in Word"); nothing else runs as far as updates care.
struct DemoRunningApps: RunningAppChecking {
    static let running: Set<String> = ["com.microsoft.Word"]
    func isRunning(bundleIdentifier: String) async -> Bool { Self.running.contains(bundleIdentifier) }
}

struct DemoConditions: SystemConditionsProvider {
    func snapshot() async -> SystemConditionsSnapshot {
        SystemConditionsSnapshot(runningBundleIdentifiers: DemoRunningApps.running)
    }
}

struct DemoReleaseNotes: ReleaseNotesLoading {
    func load(_ notes: ReleaseNotes) async throws -> ReleaseNotesContent {
        switch notes {
        case .markdown(let text): .markdown(text)
        case .html(let html): .html(html, baseURL: nil)
        case .remote: .empty
        }
    }
}

struct DemoHomebrew: HomebrewFormulaManaging {
    var isAvailable: Bool { true }
    func outdatedFormulae() async throws -> [OutdatedFormula] { DemoFixtures.formulae }
    func upgrade(_ name: String) async throws {}
    func homebrewVersion() async -> String? { "4.4.9" }
}

// MARK: - Maintenance

struct DemoCleanupScanner: CleanupScanning {
    let report: CleanupScanReport
    /// Reports this many categories, then never finishes (the "Scanning" screenshot).
    var stopsAfter: Int?
    /// Fails with this message (the "Error" screenshot).
    var failure: String?

    func scan(
        categories: Set<CleanupCategory>,
        progress: @escaping @Sendable (CleanupScanProgress) -> Void
    ) async throws -> CleanupScanReport {
        if let failure { throw DemoCleanupError(message: failure) }
        guard let stopsAfter else { return report }
        let order = CleanupCategory.allCases
        for (index, category) in order.prefix(stopsAfter).enumerated() {
            let group = report.groups.first { $0.category == category }
            progress(CleanupScanProgress(
                category: category, fractionCompleted: Double(index + 1) / Double(order.count),
                foundBytes: group?.totalSize ?? 0, foundItems: group?.items.count ?? 0
            ))
        }
        try await Task.sleep(for: .seconds(3_600))
        return report
    }
}

struct DemoCleanupError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Moves nothing. `failing` items fail with a reason; `stopsAfter` hangs mid-run (the "Cleaning" screenshot).
struct DemoCleaner: CleanupPerforming {
    var failing: [String: String] = [:]
    var stopsAfter: Int?

    func clean(_ items: [CleanupItem]) async -> CleanupResult { await clean(items) { _, _ in } }

    func clean(_ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void) async -> CleanupResult {
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        for (index, item) in items.enumerated() {
            if let stopsAfter, index >= stopsAfter { try? await Task.sleep(for: .seconds(3_600)) }
            if let reason = failing[item.displayName] {
                failed.append(CleanupFailure(item: item, reason: reason))
                progress(item, false)
            } else {
                removed.append(item)
                progress(item, true)
            }
        }
        return CleanupResult(removed: removed, failed: failed)
    }
}

struct DemoStartupScanner: StartupScanning, StartupControlling {
    var bundleURLs: [String: URL] = [:]
    func scan() async -> StartupScanResult {
        StartupScanResult(items: DemoStartupFixtures.items(bundleURLs: bundleURLs), loginItems: DemoStartupFixtures.loginItems())
    }
    func setEnabled(_ enabled: Bool, for item: StartupItem) async throws -> StartupItem {
        item.with(isEnabled: enabled, isLoaded: enabled)
    }
}

struct DemoSecurityChecker: SecurityChecking, PermissionAuditing {
    let bundleURLs: [String: URL]

    func runChecks() async -> SecurityReport {
        DemoSecurityFixtures.report(now: Date())
    }

    func audit() async -> PermissionAudit {
        .entries(DemoSecurityFixtures.permissions(bundleURLs: bundleURLs, now: Date()))
    }
}

// MARK: - Monitor

/// Steps through `DemoMonitorFixtures` curves, one tick per call.
actor DemoSystemSampler: SystemSampling {
    private var tick = 0
    func sample() async -> SystemSnapshot {
        tick += 1
        return DemoMonitorFixtures.systemSnapshot(tick: tick, now: Date())
    }
}

actor DemoProcessSampler: ProcessSampling {
    private let bundleURLs: [String: URL]
    private var tick = 0

    init(bundleURLs: [String: URL]) { self.bundleURLs = bundleURLs }

    func sample() async -> [ProcessSnapshot] {
        tick += 1
        let now = Date()
        return DemoMonitorFixtures.processes.map { process in
            let bundleURL = DemoMonitorFixtures.bundleURL(for: process, library: bundleURLs)
            let jitter = 1 + 0.06 * DemoMonitorFixtures.wave(tick, seed: Double(process.pid % 97))
            return ProcessSnapshot(
                pid: process.pid, parentPID: process.parent, name: process.name,
                executablePath: DemoMonitorFixtures.executablePath(for: process, bundleURL: bundleURL),
                bundleURL: bundleURL, bundleIdentifier: process.appBundleID, userID: process.userID,
                cpuPercent: process.cpu * jitter, memoryBytes: UInt64(process.megabytes * 1_048_576),
                threadCount: process.threads, startDate: now.addingTimeInterval(-process.startedAgo), kind: process.kind
            )
        }
    }
}

struct DemoNetworkSampler: ProcessNetworkSampling {
    func sample() async -> [Int32: NetworkThroughput]? {
        Dictionary(uniqueKeysWithValues: DemoMonitorFixtures.processes.compactMap { process in
            process.networkKB.map {
                (process.pid, NetworkThroughput(bytesInPerSecond: $0.received * 1000, bytesOutPerSecond: $0.sent * 1000))
            }
        })
    }
}

struct DemoPortScanner: PortScanning, ProcessTerminating {
    func listeningPorts() async -> [ListeningPort] {
        DemoMonitorFixtures.processes.flatMap { process in
            process.ports.map { ListeningPort(pid: process.pid, port: $0, transport: "TCP", address: "127.0.0.1") }
                + process.udpPorts.map { ListeningPort(pid: process.pid, port: $0, transport: "UDP", address: "*") }
        }
    }

    func terminate(_ process: ProcessSnapshot, mode: TerminationMode) async throws(TerminationError) {
        throw .notPermitted
    }
}

/// Per-minute usage for the last 24 hours, with the demo's two sustained heavy stretches.
struct DemoUsageRecorder: ProcessUsageRecording {
    let bundleURLs: [String: URL]
    let now: Date

    func record(now minute: Date) async -> UsageMinute? {
        let minutesAgo = Int((now.timeIntervalSince(minute) / 60).rounded())
        let hoursAgo = Double(minutesAgo) / 60
        let index = Int(minute.timeIntervalSince1970 / 60)
        // Quieter at night (between 10 and 17 hours ago), busy during the working day.
        let activity = hoursAgo > 10 && hoursAgo < 17 ? 0.15 : 1
        let apps = DemoMonitorFixtures.usageApps.map { app in
            var cpu = app.cpu * activity * (1 + 0.35 * DemoMonitorFixtures.wave(index, seed: Double(app.name.count)))
            if let stretch = app.busyStretch, stretch.contains(minutesAgo: minutesAgo) { cpu = stretch.cpu }
            let bundlePath = bundleURLs[app.bundleID]?.path ?? DemoMonitorFixtures.appPaths[app.bundleID]
            return AppUsageSample(
                id: app.bundleID, name: app.name, bundlePath: bundlePath,
                cpuPercent: max(0.1, cpu), memoryBytes: UInt64(app.megabytes * 1_048_576), topProcessName: app.topProcess
            )
        }
        return UsageMinute(timestamp: minute, seconds: 60, apps: apps.sorted { $0.cpuPercent > $1.cpuPercent })
    }
}

/// Migration lookups for renders: nothing is resolved, nothing leaves the machine.
struct DemoMigrationResolver: MigrationResolving {
    func caskToken(for app: InstalledApp) async -> String? { nil }
    func appStoreID(for app: InstalledApp) async -> Int? { nil }
}

/// The demo's security update fixes a CVE that is exploited in the wild; nothing is downloaded.
struct DemoExploitedCatalog: ExploitedVulnerabilityProviding {
    func exploited(among candidates: Set<String>) async -> Set<String> {
        candidates.intersection([DemoFixtures.securityCVE])
    }
}
