import AppUpdaterCore
import SwiftUI

/// The Coverage tab with a report: head, hero, filter bar and the three sections.
struct CoverageReportContent: View {
    let report: CoverageReport
    let sections: CoverageSections
    let data: CoverageData
    let page: CoveragePageState
    let selection: CoverageSelection?
    let actions: CoverageActions
    let onSelect: (CoverageSelection) -> Void
    let onRefresh: () -> Void
    let proxy: ScrollViewProxy

    private var isClear: Bool { report.untracked.isEmpty && report.failed.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(title: String(localized: "Coverage"), summary: CoverageSummary.text(for: report))
            CoverageHero(
                report: report,
                checkedLabel: data.checkedLabel,
                sources: CoverageSections(report: report, filter: .tracked, query: SearchQuery("")).trackedBySize,
                onFilter: { showFilter($0) },
                onShowExcluded: { showExcluded() },
                onSource: { showSource($0) }
            )
            CoverageFilterBar(report: report, shownCount: sections.shownCount, filter: filterBinding)
                .id(CoverageView.filterAnchor)
            sectionViews
        }
    }

    @ViewBuilder
    private var sectionViews: some View {
        let isSearching = !page.search.trimmingCharacters(in: .whitespaces).isEmpty
        if isClear, page.filter != .tracked, !isSearching {
            clearCard
        }
        if !sections.untracked.isEmpty {
            CoverageUntrackedSection(
                apps: sections.untracked, ignoredCount: report.ignoredCount, data: data, selection: selection,
                actions: actions, onSelect: onSelect, onShowExcluded: { showExcluded() }
            )
        }
        if !sections.failed.isEmpty {
            CoverageFailedSection(
                checks: sections.failed, data: data, selection: selection, actions: actions,
                onSelect: onSelect, onRetry: onRefresh
            )
        }
        if !sections.tracked.isEmpty {
            CoverageTrackedSection(
                sources: sections.trackedBySize, count: sections.trackedCount, data: data, selection: selection,
                expanded: page.expandedSources,
                onExpand: { kind in withAnimation(Theme.Motion.content) { _ = page.expandedSources.insert(kind) } },
                onSelect: onSelect
            )
        }
        if sections.isEmpty, isSearching {
            CoverageSection(head: nil) {
                CoverageEmptyState(
                    symbol: "magnifyingglass",
                    title: String(localized: "No apps match"),
                    message: String(localized: "Try another search term.")
                )
            }
        }
    }

    private var clearCard: some View {
        let ignored = report.ignoredCount
        let checked = report.trackedCount
        var message = checked == 1
            ? String(localized: "1 app was checked successfully.")
            : String(localized: "All \(checked) apps were checked successfully.")
        if ignored > 0 {
            message += " " + (ignored == 1
                ? String(localized: "1 ignored app is listed in Excluded.")
                : String(localized: "\(ignored) ignored apps are listed in Excluded."))
        }
        return CoverageSection(head: nil) {
            CoverageEmptyState(
                symbol: "checkmark.circle",
                tint: Theme.Palette.success,
                title: String(localized: "Every app has a working update source"),
                message: message,
                padding: EdgeInsets(top: 28, leading: 24, bottom: 30, trailing: 24)
            )
        }
    }

    private var filterBinding: Binding<CoverageFilter> {
        Binding(get: { page.filter }, set: { page.filter = $0 })
    }

    private func showFilter(_ filter: CoverageFilter) {
        withAnimation(Theme.Motion.content) {
            page.filter = filter
            proxy.scrollTo(CoverageView.filterAnchor, anchor: .top)
        }
    }

    private func showExcluded() {
        withAnimation(Theme.Motion.content) { page.show(.excluded) }
    }

    private func showSource(_ kind: UpdateSourceKind) {
        if page.filter == .attention { page.filter = .all }
        withAnimation(Theme.Motion.content) {
            proxy.scrollTo(CoverageTrackedSection.anchor(kind), anchor: .center)
        }
    }
}

/// The first check is still running (`state=loading`).
struct CoverageLoadingContent: View {
    let appCount: Int
    var progress: CheckProgress?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(title: String(localized: "Coverage"), summary: CoverageSummary.loading(appCount: appCount))
            CoverageLoadingHero(appCount: appCount, progress: progress)
            CoverageSection(head: CoverageSectionHead(
                title: String(localized: "Tracked apps by source"), meta: String(localized: "Waiting for results")
            )) {
                ForEach(0..<4, id: \.self) { index in
                    CoverageSkeletonRow()
                        .overlay(alignment: .top) {
                            if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                        }
                }
            }
        }
    }
}

/// No check has run yet (`state=empty`).
struct CoverageNoDataContent: View {
    let onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(
                title: String(localized: "Coverage"),
                summary: Text("Which update source keeps each of your apps current.")
            )
            CoverageEmptyState(
                symbol: "scope",
                title: String(localized: "No coverage data yet"),
                message: String(localized: "Check for updates to see which apps have a known update source."),
                padding: EdgeInsets(top: 110, leading: 24, bottom: 60, trailing: 24)
            ) {
                Button(action: onRefresh) {
                    Label("Check Now", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.primary)
            }
        }
    }
}
