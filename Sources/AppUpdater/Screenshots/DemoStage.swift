import AppUpdaterCore
import Foundation
import MaintenanceCore
import MonitorCore

/// The app's real view models wired to demo services, the screenshot counterpart of `AppEnvironment`.
/// Every store uses the throwaway defaults suite; nothing is started, scheduled or fetched.
@MainActor
final class DemoStage {
    let environment: DemoEnvironment
    let viewModel: UpdatesViewModel
    let menuBarViewModel: UpdatesViewModel
    let formulaeModel: FormulaeModel
    let cleanupModel: CleanupModel
    let startupModel: StartupModel
    let diskUsageModel: DiskUsageModel
    let securityModel: SecurityModel
    let monitorModel: MonitorModel
    let migrationModel = MigrationModel(resolver: DemoMigrationResolver())
    let apps: [InstalledApp]
    let bundleURLs: [String: URL]
    private let now: Date

    init(now: Date) throws {
        let environment = try DemoEnvironment()
        SystemHardwareInfo.override = DemoMonitorFixtures.hardware
        UserNames.preset(DemoMonitorFixtures.userID, as: "murat")
        // Demo window: "Macintosh HD · 158 GB free" of 494 GB, as on the System page.
        VolumeCapacity.override = VolumeCapacity(
            name: "Macintosh HD", totalBytes: 494_000_000_000, availableBytes: 158_000_000_000
        )
        let defaults = environment.defaults
        let bundleURLs = try DemoBundles.make(in: environment.subdirectory("Applications"))
        let apps = DemoFixtures.apps.map { fixture in
            InstalledApp(
                bundleIdentifier: fixture.bundleID, name: fixture.name,
                url: bundleURLs[fixture.bundleID] ?? environment.directory,
                shortVersion: fixture.version, buildVersion: nil, sparkleFeedURL: nil,
                isFromAppStore: fixture.isFromAppStore
            )
        }
        let updates = Self.updates(for: apps, now: now)
        self.environment = environment
        self.apps = apps
        self.bundleURLs = bundleURLs
        self.now = now

        viewModel = Self.makeViewModel(apps: apps, updates: updates, defaults: defaults, now: now)
        // The menu bar panel shows a short list, as on a Mac that was checked recently.
        menuBarViewModel = Self.makeViewModel(
            apps: apps,
            updates: updates.filter { DemoFixtures.menuBarUpdateIDs.contains($0.app.bundleIdentifier) },
            defaults: defaults, now: now
        )
        formulaeModel = FormulaeModel(homebrew: DemoHomebrew())
        cleanupModel = CleanupModel(
            scanner: DemoCleanupScanner(report: DemoFixtures.cleanupReport(
                home: FileManager.default.homeDirectoryForCurrentUser, now: now
            )),
            cleaner: DemoCleaner(),
            defaults: defaults
        )
        cleanupModel.appLocator = { bundleURLs[$0] }
        startupModel = StartupModel(
            scanner: DemoStartupScanner(bundleURLs: bundleURLs), controller: DemoStartupScanner()
        )
        diskUsageModel = DiskUsageModel(
            scanner: DemoDiskUsageScanner(), cleaner: DemoCleaner(),
            scanRoot: URL(fileURLWithPath: "/Users/demo", isDirectory: true),
            snapshotStore: nil
        )
        let security = DemoSecurityChecker(bundleURLs: bundleURLs)
        let dismissals = SecurityDismissalStore(defaults: defaults)
        dismissals.save(DemoSecurityFixtures.hiddenFindings)
        securityModel = SecurityModel(checker: security, auditor: security, dismissals: dismissals)
        monitorModel = MonitorModel(
            system: DemoSystemSampler(),
            processes: DemoProcessSampler(bundleURLs: bundleURLs),
            ports: DemoPortScanner(),
            network: DemoNetworkSampler(),
            terminator: DemoPortScanner(),
            currentUserID: DemoMonitorFixtures.userID
        )
        monitorModel.usageHistory = UsageHistoryModel(
            recorder: DemoUsageRecorder(bundleURLs: bundleURLs, now: now),
            store: nil, notifier: DemoUsageNotifier(), defaults: defaults
        )
    }

    /// Runs every model once against the demo services, like a first launch would.
    func prepare() async {
        await viewModel.refresh()
        await menuBarViewModel.refresh()
        await viewModel.loadHistory()
        let insights = DemoInsightsFixtures.report(apps: apps, now: now)
        viewModel.insights = insights
        DemoInsightsFixtures.seedDismissals(.report, report: insights, in: environment.defaults)
        await formulaeModel.refresh()
        stageUpdatesPage()
        await cleanupModel.scan()
        await diskUsageModel.scanAndWait()
        DemoDiskUsageScanner.applyDemoSelection(to: diskUsageModel)
        await startupModel.refresh()
        await securityModel.runCheckAndWait()
        // Fill the charts: one tick per two seconds, the network column reads every third tick.
        monitorModel.setExpanded("com.postmanlabs.mac", true)
        let start = now.addingTimeInterval(-Double(DemoMonitorFixtures.warmUpTicks) * 2)
        for tick in 0..<DemoMonitorFixtures.warmUpTicks {
            await monitorModel.sampleOnce(including: .ports, now: start.addingTimeInterval(Double(tick) * 2))
            // Selected after the first sample (the group must exist) so its sparklines fill up.
            if tick == 0 { monitorModel.select("com.microsoft.VSCode") }
        }
        if let history = monitorModel.usageHistory {
            for minute in stride(from: 24 * 60, through: 0, by: -1) {
                await history.recordOnce(now: now.addingTimeInterval(-Double(minute) * 60))
            }
        }
    }

    /// The Updates page as the demo shows it: checked rows, the notes popover and one download running.
    private func stageUpdatesPage() {
        let staged = viewModel.updates
        func id(_ bundle: String) -> String? { staged.first { $0.app.bundleIdentifier == bundle }?.id }
        UpdatesScreenshotState.selection = Set(
            ["com.google.Chrome", "com.raycast.macos", "notion.id", "com.spotify.client"].compactMap(id)
        )
        UpdatesScreenshotState.previewID = id("com.raycast.macos")
        ApplicationsScreenshotState.selectedID = "com.raycast.macos"
        if let vscode = id("com.microsoft.VSCode") {
            viewModel.installStates[vscode] = .downloading
            viewModel.downloadProgress[vscode] = DownloadProgress(receivedBytes: 50_000_000, expectedBytes: 104_000_000)
            viewModel.downloadStarts[vscode] = Date().addingTimeInterval(-11)
        }
        for formula in formulaeModel.formulae where ["git", "node"].contains(formula.name) {
            formulaeModel.toggleSelection(formula)
        }
    }

    private static func makeViewModel(
        apps: [InstalledApp], updates: [AvailableUpdate], defaults: UserDefaults, now: Date
    ) -> UpdatesViewModel {
        let services = UpdateServices(
            packageInstaller: DemoRefusingInstaller(),
            helper: DemoHelper(),
            backupStore: nil,
            history: DemoHistory(DemoHistoryFixtures.entries(now: now)),
            policies: UserDefaultsUpdatePoliciesStore(defaults: defaults),
            betaStore: BetaChannelStore(defaults: defaults),
            insights: nil,
            compatibility: CompatibilityAnalyzer(currentSystemVersion: DemoFixtures.systemVersion),
            runningApps: DemoRunningApps(),
            releaseNotesLoader: DemoReleaseNotes(),
            conditions: DemoConditions(),
            firstSeen: DemoFirstSeen(),
            vendorDetector: DemoVendorDetector(),
            downloadHosts: UserDefaultsDownloadHostStore(defaults: defaults),
            managed: .unmanaged,
            sizeProbe: DemoSizeProbe(sizes: downloadSizes(updates)),
            versionAliases: nil,
            exploitedVulnerabilities: DemoExploitedCatalog()
        )
        return UpdatesViewModel(
            scanner: DemoScanner(apps: apps),
            checker: DemoChecker(updates: updates),
            downloader: DemoRefusingInstaller(),
            installer: DemoRefusingInstaller(),
            services: services,
            exclusionStore: UserDefaultsExclusionRulesStore(defaults: defaults)
        )
    }

    private static func updates(for apps: [InstalledApp], now: Date) -> [AvailableUpdate] {
        DemoFixtures.updates.compactMap { fixture in
            guard let app = apps.first(where: { $0.bundleIdentifier == fixture.bundleID }) else { return nil }
            let file = app.name.replacingOccurrences(of: " ", with: "-") + "-\(fixture.newVersion).\(fixture.fileExtension)"
            return AvailableUpdate(
                app: app,
                newVersion: fixture.newVersion,
                downloadURL: URL(string: "https://downloads.example.com/\(file)") ?? URL(fileURLWithPath: "/"),
                source: fixture.source,
                releaseNotes: fixture.notes,
                minimumSystemVersion: fixture.minimumSystemVersion,
                publishedAt: now.addingTimeInterval(-fixture.publishedDaysAgo * 86_400)
            )
        }
    }

    private static func downloadSizes(_ updates: [AvailableUpdate]) -> [URL: Int64] {
        Dictionary(updates.compactMap { update in
            DemoFixtures.updates.first { $0.bundleID == update.app.bundleIdentifier }
                .map { (update.downloadURL, Int64($0.downloadMegabytes * 1_000_000)) }
        }) { first, _ in first }
    }
}
