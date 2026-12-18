import Foundation

/// How often the scheduled cleanup scan runs.
enum CleanupScanFrequency: String, CaseIterable, Identifiable, Sendable {
    case never
    case daily
    case weekly
    case monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .never: String(localized: "Never")
        case .daily: String(localized: "Daily")
        case .weekly: String(localized: "Weekly")
        case .monthly: String(localized: "Monthly")
        }
    }

    /// Calendar step between two runs; nil for `.never`.
    var step: DateComponents? {
        switch self {
        case .never: nil
        case .daily: DateComponents(day: 1)
        case .weekly: DateComponents(day: 7)
        case .monthly: DateComponents(month: 1)
        }
    }
}

/// `UserDefaults` keys and defaults shared by Settings and the background cleanup automation.
enum CleanupScheduleSettings {
    static let frequencyKey = "cleanup.schedule.frequency"
    static let autoCleanKey = "cleanup.schedule.autoClean"
    static let lastRunKey = "cleanup.schedule.lastRun"
    static let lowDiskEnabledKey = "cleanup.lowDisk.enabled"
    static let lowDiskThresholdKey = "cleanup.lowDisk.thresholdGB"
    /// True while a low-disk alert was posted and space hasn't recovered yet (hysteresis).
    static let lowDiskAlertedKey = "cleanup.lowDisk.alerted"

    static let defaultFrequency = CleanupScanFrequency.weekly
    static let defaultAutoClean = false
    static let defaultLowDiskEnabled = true
    static let defaultThresholdGB = 10
    static let thresholdChoicesGB = [5, 10, 20, 50]

    /// Decimal gigabytes, as Finder reports disk space.
    static let bytesPerGB: Int64 = 1_000_000_000
}

/// One read of the settings, so a run uses consistent values.
struct CleanupSchedulePreferences: Sendable {
    let frequency: CleanupScanFrequency
    let cleansAutomatically: Bool
    let lastRun: Date?
    let isLowDiskAlertEnabled: Bool
    let lowDiskThresholdGB: Int

    init(defaults: UserDefaults) {
        let rawFrequency = defaults.string(forKey: CleanupScheduleSettings.frequencyKey)
        frequency = rawFrequency.flatMap(CleanupScanFrequency.init(rawValue:)) ?? CleanupScheduleSettings.defaultFrequency
        cleansAutomatically = defaults.object(forKey: CleanupScheduleSettings.autoCleanKey) as? Bool
            ?? CleanupScheduleSettings.defaultAutoClean
        lastRun = defaults.object(forKey: CleanupScheduleSettings.lastRunKey) as? Date
        isLowDiskAlertEnabled = defaults.object(forKey: CleanupScheduleSettings.lowDiskEnabledKey) as? Bool
            ?? CleanupScheduleSettings.defaultLowDiskEnabled
        let threshold = defaults.integer(forKey: CleanupScheduleSettings.lowDiskThresholdKey)
        lowDiskThresholdGB = threshold > 0 ? threshold : CleanupScheduleSettings.defaultThresholdGB
    }

    var lowDiskThresholdBytes: Int64 { Int64(lowDiskThresholdGB) * CleanupScheduleSettings.bytesPerGB }
}

// MARK: - Pure decisions

/// When the scheduled scan is due and whether its result is worth a notification.
enum CleanupSchedulePolicy {
    /// Below this, a scan-only run stays silent.
    static let minimumReclaimableBytes: Int64 = CleanupScheduleSettings.bytesPerGB

    /// Never-run counts as due; otherwise due once `frequency`'s step has passed since `lastRun`.
    static func isDue(
        frequency: CleanupScanFrequency,
        lastRun: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard let step = frequency.step else { return false }
        guard let lastRun else { return true }
        guard let next = calendar.date(byAdding: step, to: lastRun) else { return true }
        return now >= next
    }

    static func shouldNotifyReclaimable(bytes: Int64) -> Bool {
        bytes >= minimumReclaimableBytes
    }
}

/// Low-disk alert with hysteresis: alert once below the threshold, re-arm only above threshold + margin.
enum LowDiskSpacePolicy {
    static let recoveryMarginBytes: Int64 = 2 * CleanupScheduleSettings.bytesPerGB

    enum Outcome: Equatable, Sendable {
        /// Post the alert and remember it was posted.
        case alert
        /// Space recovered: forget the earlier alert so the next drop alerts again.
        case rearm
        case unchanged
    }

    static func evaluate(freeBytes: Int64, thresholdBytes: Int64, isAlertActive: Bool) -> Outcome {
        if isAlertActive {
            return freeBytes > thresholdBytes + recoveryMarginBytes ? .rearm : .unchanged
        }
        return freeBytes < thresholdBytes ? .alert : .unchanged
    }
}
