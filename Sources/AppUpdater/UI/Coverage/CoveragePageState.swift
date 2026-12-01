import AppKit
import AppUpdaterCore
import SwiftUI

/// The page's two tabs (demo toolbar `.seg[role=tablist]`).
enum CoverageTab: Hashable {
    case coverage
    case excluded
}

/// What the inspector shows: an untracked app, a failed check or one tracked app chip.
enum CoverageSelection: Hashable {
    case untracked(String)
    case failed(String)
    case tracked(UpdateSourceKind, String)
}

/// View state shared by the page, its toolbar (published once into the window toolbar, so it must
/// read live state from an observable object) and the inspector.
@MainActor
@Observable
final class CoveragePageState {
    var tab: CoverageTab
    var filter: CoverageFilter = .all
    var search = ""
    var selection: CoverageSelection?
    var showsInspector = true
    var expandedSources: Set<UpdateSourceKind> = []
    /// The undo toast after an ignore or include (demo `#toast`).
    var toast: CoverageToastMessage?

    init(tab: CoverageTab) {
        self.tab = tab
    }

    func show(_ tab: CoverageTab) {
        guard tab != self.tab else { return }
        self.tab = tab
        search = ""
    }
}

/// Everything the page reads, from the live view model or (screenshots only) from demo fixtures.
@MainActor
struct CoverageData {
    let report: CoverageReport?
    let rules: [ExcludedRule]
    let checkedAt: Date?
    /// Duration of the last check, when known.
    let checkDuration: TimeInterval?
    let isLoading: Bool
    /// Number of apps being matched while the first check runs.
    let appCount: Int
    /// Apps answered so far while a check runs ("23 of 48 apps").
    var progress: CheckProgress?
    let iconLookup: @MainActor (String) -> NSImage?
    /// Newest version the matched source reported for a bundle id.
    let latestVersion: @MainActor (String) -> String?
    let availableUpdate: @MainActor (String) -> AvailableUpdate?
    let details: @MainActor (InstalledApp) async -> AppDetails?
    /// Since when, and for how many checks, an app's check has been failing.
    var failureStreak: @MainActor (String) -> CheckFailureStreak? = { _ in nil }
    /// Other sources that also know an app ("Fallbacks").
    var fallbacks: @MainActor (String) -> [UpdateSourceKind] = { _ in [] }

    static func live(_ viewModel: UpdatesViewModel) -> CoverageData {
        CoverageData(
            report: viewModel.coverageReport,
            rules: ExcludedRuleBuilder.rules(viewModel: viewModel),
            checkedAt: viewModel.lastChecked,
            checkDuration: viewModel.lastCheckDuration,
            isLoading: viewModel.isBusy,
            appCount: viewModel.installedApps.count,
            progress: viewModel.checkProgress,
            iconLookup: { id in viewModel.installedApps.first { $0.bundleIdentifier == id }.map { viewModel.icon(for: $0) } },
            latestVersion: { viewModel.checkResults[$0]?.latestVersion },
            availableUpdate: { id in viewModel.updates.first { $0.app.bundleIdentifier == id } },
            details: { await viewModel.details(for: $0) },
            failureStreak: { viewModel.checkFailureStreaks[$0] },
            fallbacks: { viewModel.checkResults[$0]?.fallbackSources ?? [] }
        )
    }

    func icon(for app: InstalledApp) -> NSImage {
        iconLookup(app.bundleIdentifier) ?? NSWorkspace.shared.icon(forFile: app.url.path)
    }

    /// "Checked today at 08:02 · took 14 s".
    var checkedLabel: String? {
        guard let checkedAt else { return nil }
        let time = checkedAt.formatted(date: .omitted, time: .shortened)
        var label = Calendar.current.isDateInToday(checkedAt)
            ? String(localized: "Checked today at \(time)")
            : String(localized: "Checked \(checkedAt.formatted(date: .abbreviated, time: .omitted)) at \(time)")
        if let checkDuration {
            label += " · " + String(localized: "took \(Int(checkDuration.rounded())) s")
        }
        return label
    }

    /// "Nov 26 · 6 checks", "Today · 1 check"; nil when no streak was recorded.
    func failingSince(_ bundleID: String) -> String? {
        guard let streak = failureStreak(bundleID) else { return nil }
        let day = Calendar.current.isDateInToday(streak.since)
            ? String(localized: "Today")
            : streak.since.formatted(.dateTime.month(.abbreviated).day())
        let checks = streak.checks == 1 ? String(localized: "1 check") : String(localized: "\(streak.checks) checks")
        return "\(day) · \(checks)"
    }

    /// "Homebrew cask", "—" when no other source knows the app.
    func fallbackText(_ bundleID: String) -> String {
        let names = fallbacks(bundleID).map(\.fallbackLabel)
        return names.isEmpty ? "—" : names.joined(separator: ", ")
    }

    /// "Today, 08:02" for the inspector.
    var lastCheckedShort: String {
        guard let checkedAt else { return "—" }
        let time = checkedAt.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(checkedAt)
            ? String(localized: "Today, \(time)")
            : checkedAt.formatted(date: .abbreviated, time: .shortened)
    }
}

extension UpdateSourceKind {
    /// How a fallback source is named in the inspector ("Homebrew cask").
    var fallbackLabel: String {
        self == .homebrew ? String(localized: "Homebrew cask") : coverageLabel
    }
}

/// Render-only override: the screenshot renderer injects the demo's data. Never set in the app.
private struct CoverageDemoDataKey: EnvironmentKey {
    static var defaultValue: CoverageData? { nil }
}

extension EnvironmentValues {
    var coverageDemoData: CoverageData? {
        get { self[CoverageDemoDataKey.self] }
        set { self[CoverageDemoDataKey.self] = newValue }
    }
}

/// `**bold**` runs in a localized sentence, drawn medium in `emphasis` (demo `p b`, `p .amber`).
enum CoverageMarkdown {
    static func attributed(_ string: String, size: CGFloat, emphasis: Color = Theme.Palette.textPrimary) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var text = (try? AttributedString(markdown: string, options: options)) ?? AttributedString(string)
        let ranges = text.runs
            .filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
            .map(\.range)
        for range in ranges {
            text[range].inlinePresentationIntent = nil
            text[range].font = .system(size: size, weight: .medium)
            text[range].foregroundColor = emphasis
        }
        return text
    }
}
