import SwiftUI

/// Settings › General › Scheduled Cleanup: the periodic cleanup scan and the low-disk alert.
/// Read by `CleanupScheduler` and `LowDiskSpaceMonitor` at every check; a change re-checks right away.
struct CleanupScheduleSettingsSection: View {
    @AppStorage(CleanupScheduleSettings.frequencyKey)
    private var frequency = CleanupScheduleSettings.defaultFrequency
    @AppStorage(CleanupScheduleSettings.autoCleanKey)
    private var cleansAutomatically = CleanupScheduleSettings.defaultAutoClean
    @AppStorage(CleanupScheduleSettings.lowDiskEnabledKey)
    private var isLowDiskAlertEnabled = CleanupScheduleSettings.defaultLowDiskEnabled
    @AppStorage(CleanupScheduleSettings.lowDiskThresholdKey)
    private var thresholdGB = CleanupScheduleSettings.defaultThresholdGB

    var body: some View {
        Section {
            Picker("Check for cleanup", selection: $frequency) {
                ForEach(CleanupScanFrequency.allCases) { frequency in
                    Text(frequency.title).tag(frequency)
                }
            }
            Toggle("Clean safe items automatically", isOn: $cleansAutomatically)
                .disabled(frequency == .never)
            Toggle("Warn when disk space is low", isOn: $isLowDiskAlertEnabled)
            Picker("Warn below", selection: $thresholdGB) {
                ForEach(CleanupScheduleSettings.thresholdChoicesGB, id: \.self) { gigabytes in
                    Text("\(gigabytes) GB").tag(gigabytes)
                }
            }
            .disabled(!isLowDiskAlertEnabled)
        } header: {
            Text("Scheduled Cleanup")
        } footer: {
            footnote
        }
        .onChange(of: frequency) { _, _ in settingsChanged() }
        .onChange(of: cleansAutomatically) { _, _ in settingsChanged() }
        .onChange(of: isLowDiskAlertEnabled) { _, _ in settingsChanged() }
        .onChange(of: thresholdGB) { _, _ in settingsChanged() }
    }

    @ViewBuilder
    private var footnote: some View {
        if frequency == .never {
            SettingsFootnote("Cleanup only scans when you open it. The low disk space warning opens Cleanup when you click it.")
        } else if cleansAutomatically {
            SettingsFootnote("Caches and other items that can be put back are moved to the Trash automatically. The Trash, logs and Homebrew versions are never cleaned without you.")
        } else {
            SettingsFootnote("You're notified when 1 GB or more can be cleaned up. Nothing is removed without you.")
        }
    }

    private func settingsChanged() {
        AppEnvironment.current?.cleanupAutomation.settingsChanged()
    }
}
