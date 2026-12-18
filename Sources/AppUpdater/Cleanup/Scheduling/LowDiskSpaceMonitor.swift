import Foundation
import IOKit.ps
import os

/// Free space and name of a volume.
struct VolumeSpace: Equatable, Sendable {
    let freeBytes: Int64
    let name: String

    /// "Important usage" capacity counts purgeable space, matching what Finder shows as available.
    static func read(at url: URL) -> VolumeSpace? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeLocalizedNameKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let free = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return VolumeSpace(freeBytes: free, name: values.volumeLocalizedName ?? String(localized: "your Mac"))
    }
}

/// Battery state for deferring background work.
enum PowerState {
    static let lowBatteryPercent = 20

    /// True when running on the internal battery below `lowBatteryPercent`. Desktops are never low.
    static func isOnLowBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let onBattery = description[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 100
            let maximum = max(description[kIOPSMaxCapacityKey] as? Int ?? 100, 1)
            return onBattery && current * 100 / maximum < lowBatteryPercent
        }
        return false
    }
}

/// Checks the home volume's free space at launch and every 30 minutes; alerts once when it drops
/// below the threshold and again only after it has recovered (see `LowDiskSpacePolicy`).
@MainActor
final class LowDiskSpaceMonitor {
    static let checkInterval: Duration = .seconds(30 * 60)

    private let defaults: UserDefaults
    private let notifier: any CleanupNotifying
    private let readSpace: @MainActor () -> VolumeSpace?
    private let logger = Logger(subsystem: "com.macappupdater", category: "LowDiskSpace")
    private var loop: Task<Void, Never>?

    init(
        defaults: UserDefaults = .standard,
        notifier: any CleanupNotifying = CleanupNotifier(),
        readSpace: @escaping @MainActor () -> VolumeSpace? = { VolumeSpace.read(at: URL.homeDirectory) }
    ) {
        self.defaults = defaults
        self.notifier = notifier
        self.readSpace = readSpace
    }

    func start() {
        guard loop == nil else { return }
        loop = RepeatingTask.start(initialDelay: .zero, interval: Self.checkInterval) { [weak self] in
            await self?.check()
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    func check() async {
        let preferences = CleanupSchedulePreferences(defaults: defaults)
        guard preferences.isLowDiskAlertEnabled else { return }
        guard let space = readSpace() else {
            logger.error("Could not read free disk space of the home volume")
            return
        }
        let isAlertActive = defaults.bool(forKey: CleanupScheduleSettings.lowDiskAlertedKey)
        switch LowDiskSpacePolicy.evaluate(
            freeBytes: space.freeBytes, thresholdBytes: preferences.lowDiskThresholdBytes, isAlertActive: isAlertActive
        ) {
        case .alert:
            logger.notice("Low disk space: \(space.freeBytes, privacy: .public) bytes free")
            defaults.set(true, forKey: CleanupScheduleSettings.lowDiskAlertedKey)
            await notifier.notifyLowDiskSpace(freeBytes: space.freeBytes, volumeName: space.name)
        case .rearm:
            defaults.set(false, forKey: CleanupScheduleSettings.lowDiskAlertedKey)
        case .unchanged:
            break
        }
    }
}

/// A main-actor loop: waits `initialDelay`, then runs `work` every `interval` until cancelled.
enum RepeatingTask {
    @MainActor
    static func start(
        initialDelay: Duration,
        interval: Duration,
        work: @escaping @MainActor () async -> Void
    ) -> Task<Void, Never> {
        Task { @MainActor in
            if initialDelay > .zero {
                do { try await Task.sleep(for: initialDelay) } catch { return }
            }
            while !Task.isCancelled {
                await work()
                do { try await Task.sleep(for: interval) } catch { return }
            }
        }
    }
}
