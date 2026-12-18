import Foundation
import Testing
@testable import AppUpdater

@Suite("Cleanup schedule decisions")
struct CleanupScheduleTests {
    private static let gigabyte = CleanupScheduleSettings.bytesPerGB
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// 2027-01-15 12:00 UTC.
    private static let lastRun = Date(timeIntervalSince1970: 1_800_014_400)

    private static func date(_ days: Int = 0, months: Int = 0, seconds: TimeInterval = 0) -> Date {
        let shifted = calendar.date(byAdding: DateComponents(month: months, day: days), to: lastRun)!
        return shifted.addingTimeInterval(seconds)
    }

    private func isDue(_ frequency: CleanupScanFrequency, lastRun: Date? = CleanupScheduleTests.lastRun, now: Date) -> Bool {
        CleanupSchedulePolicy.isDue(frequency: frequency, lastRun: lastRun, now: now, calendar: Self.calendar)
    }

    // MARK: Due

    @Test("daily is due once a day has passed")
    func daily() {
        #expect(!isDue(.daily, now: Self.date(1, seconds: -1)))
        #expect(isDue(.daily, now: Self.date(1)))
        #expect(isDue(.daily, now: Self.date(3)))
    }

    @Test("weekly is due after seven days")
    func weekly() {
        #expect(!isDue(.weekly, now: Self.date(6)))
        #expect(!isDue(.weekly, now: Self.date(7, seconds: -1)))
        #expect(isDue(.weekly, now: Self.date(7)))
    }

    @Test("monthly is due after one calendar month")
    func monthly() {
        #expect(!isDue(.monthly, now: Self.date(27)))
        #expect(!isDue(.monthly, now: Self.date(months: 1, seconds: -1)))
        #expect(isDue(.monthly, now: Self.date(months: 1)))
    }

    @Test("a schedule that never ran is due right away", arguments: [CleanupScanFrequency.daily, .weekly, .monthly])
    func neverRunIsDue(frequency: CleanupScanFrequency) {
        #expect(isDue(frequency, lastRun: nil, now: Self.lastRun))
    }

    @Test("never is never due")
    func neverIsNeverDue() {
        #expect(!isDue(.never, lastRun: nil, now: Self.lastRun))
        #expect(!isDue(.never, now: Self.date(400)))
    }

    // MARK: Notifications

    @Test("a scan-only run notifies from 1 GB reclaimable")
    func notifyThreshold() {
        #expect(CleanupSchedulePolicy.minimumReclaimableBytes == 1_000_000_000)
        #expect(!CleanupSchedulePolicy.shouldNotifyReclaimable(bytes: Self.gigabyte - 1))
        #expect(CleanupSchedulePolicy.shouldNotifyReclaimable(bytes: Self.gigabyte))
        #expect(CleanupSchedulePolicy.shouldNotifyReclaimable(bytes: 5 * Self.gigabyte))
    }

    // MARK: Low disk space

    @Test("the low-disk alert fires once below the threshold, then stays quiet")
    func lowDiskAlertsOnce() {
        let threshold = 10 * Self.gigabyte

        #expect(LowDiskSpacePolicy.evaluate(freeBytes: threshold, thresholdBytes: threshold, isAlertActive: false) == .unchanged)
        #expect(LowDiskSpacePolicy.evaluate(freeBytes: threshold - 1, thresholdBytes: threshold, isAlertActive: false) == .alert)
        #expect(LowDiskSpacePolicy.evaluate(freeBytes: threshold - 1, thresholdBytes: threshold, isAlertActive: true) == .unchanged)
        #expect(LowDiskSpacePolicy.evaluate(freeBytes: Self.gigabyte, thresholdBytes: threshold, isAlertActive: true) == .unchanged)
    }

    @Test("the alert re-arms only above the threshold plus 2 GB")
    func lowDiskRearms() {
        let threshold = 10 * Self.gigabyte
        let margin = 2 * Self.gigabyte

        #expect(LowDiskSpacePolicy.recoveryMarginBytes == margin)
        #expect(LowDiskSpacePolicy.evaluate(freeBytes: threshold + 1, thresholdBytes: threshold, isAlertActive: true) == .unchanged)
        #expect(LowDiskSpacePolicy.evaluate(freeBytes: threshold + margin, thresholdBytes: threshold, isAlertActive: true) == .unchanged)
        #expect(LowDiskSpacePolicy.evaluate(freeBytes: threshold + margin + 1, thresholdBytes: threshold, isAlertActive: true) == .rearm)
    }

    @Test("a drop, recovery and second drop alert twice")
    func lowDiskSequence() {
        let threshold = 10 * Self.gigabyte
        let readings: [Int64] = [15, 9, 8, 11, 13, 9].map { $0 * Self.gigabyte }
        var isAlertActive = false
        var alerts = 0

        for free in readings {
            switch LowDiskSpacePolicy.evaluate(freeBytes: free, thresholdBytes: threshold, isAlertActive: isAlertActive) {
            case .alert:
                alerts += 1
                isAlertActive = true
            case .rearm:
                isAlertActive = false
            case .unchanged:
                break
            }
        }

        #expect(alerts == 2)
        #expect(isAlertActive)
    }

    // MARK: Preferences

    @Test("preferences fall back to defaults and read stored values")
    func preferencesReadDefaults() throws {
        let defaults = try #require(TestDefaults.suite(named: "CleanupSchedule.\(UUID().uuidString)"))

        let fallback = CleanupSchedulePreferences(defaults: defaults)
        #expect(fallback.frequency == .weekly)
        #expect(!fallback.cleansAutomatically)
        #expect(fallback.lastRun == nil)
        #expect(fallback.isLowDiskAlertEnabled)
        #expect(fallback.lowDiskThresholdBytes == 10 * Self.gigabyte)

        defaults.set(CleanupScanFrequency.never.rawValue, forKey: CleanupScheduleSettings.frequencyKey)
        defaults.set(true, forKey: CleanupScheduleSettings.autoCleanKey)
        defaults.set(Self.lastRun, forKey: CleanupScheduleSettings.lastRunKey)
        defaults.set(false, forKey: CleanupScheduleSettings.lowDiskEnabledKey)
        defaults.set(20, forKey: CleanupScheduleSettings.lowDiskThresholdKey)

        let stored = CleanupSchedulePreferences(defaults: defaults)
        #expect(stored.frequency == .never)
        #expect(stored.cleansAutomatically)
        #expect(stored.lastRun == Self.lastRun)
        #expect(!stored.isLowDiskAlertEnabled)
        #expect(stored.lowDiskThresholdBytes == 20 * Self.gigabyte)
    }
}
