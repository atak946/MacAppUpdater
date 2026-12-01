import AppUpdaterCore
import Foundation
import Observation

/// Which of the demo's states the page shows (`data-state`: report/clear, loading, first).
enum InsightsPhase: Equatable {
    case report
    case loading
    case firstRun
}

/// The warnings filter (`.seg.filter`): all, or one severity.
enum InsightsSeverityFilter: Hashable {
    case all
    case critical
    case warning
    case info

    func admits(_ severity: WarningSeverity) -> Bool {
        switch self {
        case .all: true
        case .critical: severity == .critical
        case .warning: severity == .warning
        case .info: severity == .info
        }
    }
}

/// Page state owned by `InsightsView`. A reference type so the window toolbar, which is published
/// once when the page appears, keeps reading live values.
@MainActor
@Observable
final class InsightsPageState {
    var search = ""
    var filter: InsightsSeverityFilter = .all
    var showsInspector = true
    var showsDismissed = false
    /// `AppWarningEntry.id` of the selected warning; nil falls back to the most urgent one.
    var selection: String?
    /// User toggles; groups without an entry use the severity default (info starts collapsed).
    var collapseOverrides: [WarningCategory: Bool] = [:]

    // Mirrors of the caller's inputs, for the toolbar.
    var phase: InsightsPhase = .firstRun
    var generatedAt: Date?
    var appCount: Int?
}

/// Everything the report state draws, derived from the report, the dismissals and the page state.
struct InsightsPageContent {
    /// Library-wide report: headline and glance counts never change while searching.
    let fullReport: InsightsReport
    /// The report narrowed by the search field.
    let report: InsightsReport
    let dismissals: WarningDismissals
    let filter: InsightsSeverityFilter
    let showsDismissed: Bool
    let collapseOverrides: [WarningCategory: Bool]

    @MainActor
    init(fullReport: InsightsReport, dismissals: WarningDismissals, state: InsightsPageState) {
        self.fullReport = fullReport
        report = fullReport.filtered(by: SearchQuery(state.search))
        self.dismissals = dismissals
        filter = state.filter
        showsDismissed = state.showsDismissed
        collapseOverrides = state.collapseOverrides
    }

    // MARK: Counts

    /// Active (not dismissed, not hidden) warnings of the whole library.
    var libraryActive: [AppWarningEntry] { dismissals.visible(fullReport.allWarningEntries) }
    var libraryCriticalCount: Int { libraryActive.count { $0.warning.severity == .critical } }

    /// Active warnings matching the search, for the section count and the filter counts.
    var active: [AppWarningEntry] { dismissals.visible(report.allWarningEntries) }

    func activeCount(_ filter: InsightsSeverityFilter) -> Int {
        active.count { filter.admits($0.warning.severity) }
    }

    /// Warnings dismissed one by one (not by hiding their kind).
    var dismissedCount: Int {
        fullReport.allWarningEntries.count { dismissals.entryKeys.contains($0.dismissalKey) }
    }

    var hiddenKindCount: Int {
        Set(fullReport.allWarningEntries.map(\.warning.kind.category)).intersection(dismissals.hiddenCategories).count
    }

    /// Nothing left to act on: the all-clear card replaces the groups and the inspector goes away.
    var isClear: Bool { libraryActive.isEmpty && !showsDismissed }

    // MARK: Groups

    /// Kinds to show: individually dismissed rows only while "Show Dismissed" is on; a hidden kind
    /// stays as a dimmed header with "Show This Kind".
    var groups: [WarningCategoryGroup] {
        let pool = report.allWarningEntries.filter { entry in
            showsDismissed || !dismissals.entryKeys.contains(entry.dismissalKey)
        }
        return WarningCategoryGroup.make(from: pool).filter { filter.admits($0.severity) }
    }

    func isCollapsed(_ group: WarningCategoryGroup) -> Bool {
        collapseOverrides[group.category] ?? (group.severity == .info)
    }

    func isHidden(_ group: WarningCategoryGroup) -> Bool {
        dismissals.isHidden(group.category)
    }

    func isDismissed(_ entry: AppWarningEntry) -> Bool {
        dismissals.isDismissed(entry)
    }

    /// Rows the arrow keys walk through: open, visible groups in display order.
    var navigableEntries: [AppWarningEntry] {
        groups.filter { !isCollapsed($0) && !isHidden($0) }.flatMap(\.entries)
    }

    /// The most urgent active warning, the inspector's default subject.
    var defaultSelection: AppWarningEntry? {
        navigableEntries.first { !isDismissed($0) } ?? groups.flatMap(\.entries).first { !isDismissed($0) }
    }

    func entry(_ id: String?) -> AppWarningEntry? {
        guard let id else { return nil }
        return groups.lazy.flatMap(\.entries).first { $0.id == id }
    }

    func insight(for entry: AppWarningEntry) -> AppInsight? {
        fullReport.apps.first { $0.id == entry.app.id }
    }

    /// Bytes the unused apps take, for "9.2 GB to reclaim".
    var unusedBytes: Int64 { fullReport.unusedApps.reduce(Int64(0)) { $0 + ($1.sizeInBytes ?? 0) } }
}
