import Foundation
import MaintenanceCore
import SwiftUI

/// Settings › General › Cleanup Rules: when Cleanup counts a file as large, old or idle.
/// Writes the keys `CleanupThresholdStore` reads at the start of every scan.
struct CleanupThresholdSettingsSection: View {
    @AppStorage(CleanupThresholds.largeFileMinimumSizeKey)
    private var largeFileSizeMB = CleanupThresholds.defaultLargeFileMinimumSizeMB
    @AppStorage(CleanupThresholds.largeFileIdleDaysKey)
    private var largeFileIdleDays = CleanupThresholds.defaultLargeFileIdleDays
    @AppStorage(CleanupThresholds.installerAgeDaysKey)
    private var installerAgeDays = CleanupThresholds.defaultInstallerAgeDays
    @AppStorage(CleanupThresholds.projectIdleDaysKey)
    private var projectIdleDays = CleanupThresholds.defaultProjectIdleDays

    var body: some View {
        Section {
            Picker("Large files are at least", selection: $largeFileSizeMB) {
                ForEach(choices(CleanupThresholds.largeFileMinimumSizeChoicesMB, current: largeFileSizeMB), id: \.self) { megabytes in
                    Text(Self.sizeTitle(megabytes)).tag(megabytes)
                }
            }
            dayPicker("Large files unopened for", selection: $largeFileIdleDays, choices: CleanupThresholds.largeFileIdleDayChoices)
            dayPicker("Installers older than", selection: $installerAgeDays, choices: CleanupThresholds.installerAgeDayChoices)
            dayPicker("Projects untouched for", selection: $projectIdleDays, choices: CleanupThresholds.projectIdleDayChoices)
            Button("Restore Defaults", action: restoreDefaults)
                .disabled(isDefault)
        } header: {
            Text("Cleanup Rules")
        } footer: {
            SettingsFootnote("Applies from the next Cleanup scan. Lower values suggest more items; review each one before removing it.")
        }
    }

    private func dayPicker(_ title: LocalizedStringKey, selection: Binding<Int>, choices: [Int]) -> some View {
        Picker(title, selection: selection) {
            ForEach(self.choices(choices, current: selection.wrappedValue), id: \.self) { days in
                Text("\(days) days").tag(days)
            }
        }
    }

    /// Keeps a hand-edited value selectable so the picker never shows blank.
    private func choices(_ values: [Int], current: Int) -> [Int] {
        values.contains(current) ? values : (values + [current]).sorted()
    }

    /// "100 MB", "1 GB", "5 GB".
    private static func sizeTitle(_ megabytes: Int) -> String {
        megabytes >= 1_024 && megabytes % 1_024 == 0
            ? String(localized: "\(megabytes / 1_024) GB")
            : String(localized: "\(megabytes) MB")
    }

    private var isDefault: Bool {
        largeFileSizeMB == CleanupThresholds.defaultLargeFileMinimumSizeMB
            && largeFileIdleDays == CleanupThresholds.defaultLargeFileIdleDays
            && installerAgeDays == CleanupThresholds.defaultInstallerAgeDays
            && projectIdleDays == CleanupThresholds.defaultProjectIdleDays
    }

    private func restoreDefaults() {
        largeFileSizeMB = CleanupThresholds.defaultLargeFileMinimumSizeMB
        largeFileIdleDays = CleanupThresholds.defaultLargeFileIdleDays
        installerAgeDays = CleanupThresholds.defaultInstallerAgeDays
        projectIdleDays = CleanupThresholds.defaultProjectIdleDays
    }
}
