import Foundation

/// The user-adjustable cleanup thresholds, each limited to a short list of choices.
/// Sizes are stored in mebibytes and ages in days so `@AppStorage` can bind them directly.
public enum CleanupThresholds {
    // MARK: Keys

    public static let largeFileMinimumSizeKey = "cleanup.thresholds.largeFileMinimumSizeMB"
    public static let largeFileIdleDaysKey = "cleanup.thresholds.largeFileIdleDays"
    public static let installerAgeDaysKey = "cleanup.thresholds.installerAgeDays"
    public static let projectIdleDaysKey = "cleanup.thresholds.projectIdleDays"

    public static let allKeys = [largeFileMinimumSizeKey, largeFileIdleDaysKey, installerAgeDaysKey, projectIdleDaysKey]

    // MARK: Defaults and choices (defaults match `CleanupScanConfiguration`)

    public static let defaultLargeFileMinimumSizeMB = 500
    public static let largeFileMinimumSizeChoicesMB = [100, 250, 500, 1_024, 5_120]

    public static let defaultLargeFileIdleDays = 180
    public static let largeFileIdleDayChoices = [30, 90, 180, 365]

    public static let defaultInstallerAgeDays = 30
    public static let installerAgeDayChoices = [7, 30, 90]

    public static let defaultProjectIdleDays = 30
    public static let projectIdleDayChoices = [7, 14, 30, 90]

    /// `value` when it is one of `choices`, else `fallback`; guards against hand-edited defaults.
    public static func validated(_ value: Int, in choices: [Int], fallback: Int) -> Int {
        choices.contains(value) ? value : fallback
    }
}

/// `UserDefaults`-backed thresholds read by `FileSystemCleanupScanner` at the start of every scan.
/// Settings writes the same keys through `@AppStorage`, so changes apply to the next scan.
public final class CleanupThresholdStore: @unchecked Sendable {
    // UserDefaults is thread-safe; the lock keeps one configuration read consistent with a reset.
    private let defaults: UserDefaults
    private let base: CleanupScanConfiguration
    private let lock = NSLock()

    /// `base` supplies every value that is not user-adjustable (limits, cache size, report age).
    public init(defaults: UserDefaults = .standard, base: CleanupScanConfiguration = CleanupScanConfiguration()) {
        self.defaults = defaults
        self.base = base
    }

    /// The scan configuration with the user's choices applied over `base`.
    public func configuration() -> CleanupScanConfiguration {
        lock.withLock {
            var configuration = base
            configuration.largeFileMinimumSize = Int64(largeFileMinimumSizeMB) * CleanupScanConfiguration.megabyte
            configuration.largeFileMinimumIdleAge = TimeInterval(largeFileIdleDays) * CleanupScanConfiguration.day
            configuration.installerMinimumAge = TimeInterval(installerAgeDays) * CleanupScanConfiguration.day
            configuration.projectArtifactMinimumIdleAge = TimeInterval(projectIdleDays) * CleanupScanConfiguration.day
            return configuration
        }
    }

    /// Removes every stored choice so the defaults apply again.
    public func restoreDefaults() {
        lock.withLock {
            CleanupThresholds.allKeys.forEach(defaults.removeObject(forKey:))
        }
    }

    // MARK: Stored values

    private var largeFileMinimumSizeMB: Int {
        read(CleanupThresholds.largeFileMinimumSizeKey,
             choices: CleanupThresholds.largeFileMinimumSizeChoicesMB,
             fallback: CleanupThresholds.defaultLargeFileMinimumSizeMB)
    }

    private var largeFileIdleDays: Int {
        read(CleanupThresholds.largeFileIdleDaysKey,
             choices: CleanupThresholds.largeFileIdleDayChoices,
             fallback: CleanupThresholds.defaultLargeFileIdleDays)
    }

    private var installerAgeDays: Int {
        read(CleanupThresholds.installerAgeDaysKey,
             choices: CleanupThresholds.installerAgeDayChoices,
             fallback: CleanupThresholds.defaultInstallerAgeDays)
    }

    private var projectIdleDays: Int {
        read(CleanupThresholds.projectIdleDaysKey,
             choices: CleanupThresholds.projectIdleDayChoices,
             fallback: CleanupThresholds.defaultProjectIdleDays)
    }

    private func read(_ key: String, choices: [Int], fallback: Int) -> Int {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return CleanupThresholds.validated(defaults.integer(forKey: key), in: choices, fallback: fallback)
    }
}
