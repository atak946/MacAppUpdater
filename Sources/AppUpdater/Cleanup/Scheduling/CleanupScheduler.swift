import Foundation
import MaintenanceCore
import os
import UserNotifications

/// Scheduled cleanup scan: checks hourly whether the chosen frequency is due, then either cleans the
/// unattended categories (`CleanupModel.cleanUnattended()`) or scans them with its own scanner and
/// notifies when enough can be cleaned. The scan-only path never touches `CleanupModel`'s state, so an
/// open Cleanup screen isn't disturbed; while the model is busy the run waits for the next check.
@MainActor
final class CleanupScheduler {
    static let checkInterval: Duration = .seconds(60 * 60)
    /// Leaves launch work (update check, first window) a head start.
    static let launchDelay: Duration = .seconds(2 * 60)

    private let model: CleanupModel
    private let scanner: any CleanupScanning
    private let exclusions: CleanupExclusionStore
    private let notifier: any CleanupNotifying
    private let defaults: UserDefaults
    private let isOnLowBattery: @MainActor () -> Bool
    private let logger = Logger(subsystem: "com.macappupdater", category: "CleanupScheduler")
    private var loop: Task<Void, Never>?
    private var isRunning = false

    init(
        model: CleanupModel,
        scanner: any CleanupScanning,
        defaults: UserDefaults = .standard,
        notifier: any CleanupNotifying = CleanupNotifier(),
        exclusions: CleanupExclusionStore? = nil,
        isOnLowBattery: @escaping @MainActor () -> Bool = { PowerState.isOnLowBattery() }
    ) {
        self.model = model
        self.scanner = scanner
        self.defaults = defaults
        self.notifier = notifier
        self.exclusions = exclusions ?? CleanupExclusionStore(defaults: defaults)
        self.isOnLowBattery = isOnLowBattery
    }

    func start() {
        guard loop == nil else { return }
        loop = RepeatingTask.start(initialDelay: Self.launchDelay, interval: Self.checkInterval) { [weak self] in
            await self?.runIfDue()
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// Runs when due and possible; otherwise returns and the next hourly check tries again.
    func runIfDue(now: Date = Date()) async {
        let preferences = CleanupSchedulePreferences(defaults: defaults)
        guard !isRunning,
              CleanupSchedulePolicy.isDue(frequency: preferences.frequency, lastRun: preferences.lastRun, now: now)
        else { return }
        guard !model.isBusy else {
            logger.info("Scheduled cleanup postponed: Cleanup is busy")
            return
        }
        guard !isOnLowBattery() else {
            logger.info("Scheduled cleanup postponed: low battery")
            return
        }
        isRunning = true
        defer { isRunning = false }
        do {
            if preferences.cleansAutomatically {
                guard try await runAutoClean() else { return }
            } else {
                try await runScanOnly()
            }
        } catch {
            // Recorded as run anyway, so a persistent failure doesn't retry every hour.
            logger.error("Scheduled cleanup failed: \(error.localizedDescription, privacy: .public)")
        }
        defaults.set(now, forKey: CleanupScheduleSettings.lastRunKey)
    }

    /// False when the model started a scan or clean meanwhile (nothing ran).
    private func runAutoClean() async throws -> Bool {
        guard let result = try await model.cleanUnattended() else {
            logger.info("Scheduled cleanup postponed: Cleanup became busy")
            return false
        }
        logger.notice("Scheduled cleanup removed \(result.removed.count, privacy: .public) items")
        if result.reclaimedBytes > 0 {
            await notifier.notifyCleaned(bytes: result.reclaimedBytes)
        }
        return true
    }

    private func runScanOnly() async throws {
        let scanned = try await scanner.scan(categories: CleanupModel.unattendedCategories) { _ in }
        let bytes = Self.reclaimableBytes(in: exclusions.exclusions.filtering(scanned))
        logger.info("Scheduled cleanup scan found \(bytes, privacy: .public) bytes")
        if CleanupSchedulePolicy.shouldNotifyReclaimable(bytes: bytes) {
            await notifier.notifyReclaimable(bytes: bytes)
        }
    }

    /// What `cleanUnattended()` would remove from `report`: preselected items of the unattended categories.
    static func reclaimableBytes(in report: CleanupScanReport) -> Int64 {
        let selected = CleanupModel.defaultSelection(for: report)
        return report.groups
            .filter { CleanupModel.unattendedCategories.contains($0.category) }
            .flatMap(\.items)
            .filter { selected.contains($0.id) }
            .reduce(0) { $0 + $1.sizeInBytes }
    }
}

/// Owns the scheduled cleanup scan, the low-disk alert and notification-click routing.
@MainActor
final class CleanupAutomation {
    let scheduler: CleanupScheduler
    let diskMonitor: LowDiskSpaceMonitor
    /// `UNUserNotificationCenter.delegate` is weak; kept alive here.
    private let clickRouter = NotificationClickRouter()

    init(cleanupModel: CleanupModel, scanner: any CleanupScanning, defaults: UserDefaults = .standard) {
        let notifier = CleanupNotifier()
        scheduler = CleanupScheduler(model: cleanupModel, scanner: scanner, defaults: defaults, notifier: notifier)
        diskMonitor = LowDiskSpaceMonitor(defaults: defaults, notifier: notifier)
    }

    func start() {
        if CleanupNotifier.isAvailable {
            UNUserNotificationCenter.current().delegate = clickRouter
        }
        scheduler.start()
        diskMonitor.start()
    }

    func stop() {
        scheduler.stop()
        diskMonitor.stop()
    }

    /// Settings changed: re-evaluate now instead of waiting for the next check.
    func settingsChanged() {
        Task {
            await diskMonitor.check()
            await scheduler.runIfDue()
        }
    }
}
