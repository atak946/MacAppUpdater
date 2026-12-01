import AppUpdaterCore
import Foundation

/// Insights page demo data, mirroring docs/ideas/ui-redesign/pages/insights.html: 13 warnings in
/// eight kinds (2 critical, 3 attention, the rest info), two of them dismissed, three apps unused
/// for 90+ days and two Intel-only apps. Demo apps stand in for the apps the fixtures don't have
/// (iTerm2 for Warp, Docker for Sublime Text, Steam and VLC for Kindle and Audacity…).
enum DemoInsightsFixtures {
    /// The demo's library totals ("48 apps use 61.8 GB on disk").
    static let totalApps = 48
    static let totalBytes: Int64 = 61_800_000_000
    /// The demo's analyzing card: 31 of 48 done, sizes and launch dates measured, Parallels in flight.
    static let loadingProgress = InsightsProgress(
        total: totalApps, sized: totalApps, launchDates: totalApps, done: 31, current: "Parallels Desktop", sequence: 1
    )

    /// Demo states with screenshots: the report, and "clear" with every warning dismissed.
    enum State: String, CaseIterable {
        case report
        case clear
    }

    private static let day: TimeInterval = 86_400

    /// Not opened for 90+ days (GarageBand, Parallels Desktop and Zoom in the demo).
    private static let unusedDays: [String: Double] = [
        "com.apple.garageband10": 381,
        "com.parallels.desktop.console": 211,
        "us.zoom.xos": 123,
    ]

    private static let intelOnly: Set<String> = ["com.amazon.Kindle", "org.audacityteam.audacity"]

    /// Demo `WARN` w1–w13, on the same apps.
    private static let warnings: [String: [AppWarning]] = [
        "dev.warp.Warp-Stable": [AppWarning(.teamIdentifierChanged(old: "4QMWG8QH9L", new: "2BBY89MBSN"))],
        "com.sublimetext.4": [AppWarning(.updateRequiresNewerMacOS(required: "15.4"))],
        "com.amazon.Kindle": [AppWarning(.intelOnly)],
        "org.audacityteam.audacity": [
            AppWarning(.intelOnly),
            AppWarning(.notNotarized(reason: "a sealed resource is missing or invalid", scope: .installedApp)),
        ],
        "com.yujitach.MenuMeters": [
            AppWarning(.unsigned),
            AppWarning(.notNotarized(reason: "no usable signature", scope: .installedApp)),
        ],
        "com.apple.garageband10": [AppWarning(.notOpenedInLongTime(days: 381))],
        "com.parallels.desktop.console": [AppWarning(.notOpenedInLongTime(days: 211))],
        "us.zoom.xos": [AppWarning(.notOpenedInLongTime(days: 123))],
        "com.microsoft.Word": [AppWarning(.managedByVendor(updaterName: "Microsoft AutoUpdate"))],
        "com.bitwarden.desktop": [AppWarning(.downloadHostChanged(previous: "github.com", current: "artifacts.bitwarden.com"))],
        "com.raycast.macos": [AppWarning(.downloadHostChanged(previous: "api.raycast.app", current: "releases.raycast.com"))],
    ]

    /// Dismissed in the report state, like the demo's w12 and w13.
    private static let dismissedInReport: Set<String> = [
        "com.yujitach.MenuMeters|\(WarningCategory.appNotNotarized.rawValue)",
        "com.raycast.macos|\(WarningCategory.downloadHostChanged.rawValue)",
    ]

    static func report(apps: [InstalledApp], now: Date) -> InsightsReport {
        let insights = apps.compactMap { app -> AppInsight? in
            guard let fixture = DemoFixtures.apps.first(where: { $0.bundleID == app.bundleIdentifier }) else { return nil }
            let daysAgo = unusedDays[app.bundleIdentifier] ?? fixture.lastUsedDaysAgo
            return AppInsight(
                app: app,
                sizeInBytes: Int64(fixture.megabytes * 1_000_000),
                lastUsedDate: now.addingTimeInterval(-daysAgo * day),
                isIntelOnly: intelOnly.contains(app.bundleIdentifier),
                warnings: warnings[app.bundleIdentifier] ?? []
            )
        }
        let built = InsightsBuilder().build(from: insights, now: now.addingTimeInterval(-4 * 60))
        return InsightsReport(
            generatedAt: built.generatedAt,
            apps: built.apps,
            totalApps: totalApps,
            totalSizeInBytes: totalBytes,
            largestApps: built.largestApps,
            unusedApps: built.unusedApps,
            intelOnlyApps: built.intelOnlyApps,
            warningGroups: built.warningGroups
        )
    }

    /// What the user has dismissed in `state`: two warnings for the report, all of them for "clear".
    static func dismissals(_ state: State, report: InsightsReport) -> WarningDismissals {
        let entries = report.allWarningEntries.filter { entry in
            switch state {
            case .report:
                dismissedInReport.contains("\(entry.app.bundleIdentifier)|\(entry.warning.kind.category.rawValue)")
            case .clear:
                true
            }
        }
        return WarningDismissals(entryKeys: Set(entries.map(\.dismissalKey)))
    }

    /// Stores `state`'s dismissals where the page's `@AppStorage` reads them.
    static func seedDismissals(_ state: State, report: InsightsReport, in defaults: UserDefaults) {
        defaults.set(dismissals(state, report: report).rawValue, forKey: WarningDismissals.defaultsKey)
    }
}
