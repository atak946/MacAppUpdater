import AppUpdaterCore
import SwiftUI

/// The Coverage page's status filter.
enum CoverageFilter: CaseIterable, Hashable {
    case all
    /// No source, or a check that failed.
    case attention
    case tracked

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .attention: String(localized: "Needs attention")
        case .tracked: String(localized: "Tracked")
        }
    }
}

/// What the page lists after the filter and search are applied, one value per section.
struct CoverageSections {
    let untracked: [InstalledApp]
    let failed: [FailedCoverageCheck]
    let tracked: [SourceCoverage]

    init(report: CoverageReport, filter: CoverageFilter, query: SearchQuery) {
        let showsAttention = filter != .tracked
        let showsTracked = filter != .attention
        untracked = showsAttention ? query.filter(report.untracked, fields: Self.fields) : []
        failed = showsAttention
            ? query.filter(report.failed) { Self.fields($0.app) + $0.errors.map(Optional.some) }
            : []
        tracked = showsTracked ? Self.tracked(report.bySource, query: query) : []
    }

    var trackedCount: Int { tracked.reduce(0) { $0 + $1.apps.count } }

    /// Distinct apps shown: an app tracked through a fallback also appears under failed checks.
    var shownCount: Int {
        let trackedIDs = Set(tracked.flatMap(\.apps).map(\.bundleIdentifier))
        let blocked = failed.filter { !trackedIDs.contains($0.app.bundleIdentifier) }
        return untracked.count + blocked.count + trackedIDs.count
    }

    var isEmpty: Bool { untracked.isEmpty && failed.isEmpty && tracked.isEmpty }

    /// Badge count per filter, ignoring the search.
    static func count(_ filter: CoverageFilter, in report: CoverageReport) -> Int {
        switch filter {
        case .all: report.trackedCount + report.notUpdatedCount
        case .attention: report.untracked.count + report.failed.count
        case .tracked: report.trackedCount
        }
    }

    /// Tracked sources, largest first (stable, so ties keep the source order).
    var trackedBySize: [SourceCoverage] {
        tracked.enumerated()
            .sorted { $0.element.apps.count != $1.element.apps.count
                ? $0.element.apps.count > $1.element.apps.count : $0.offset < $1.offset }
            .map(\.element)
    }

    private static func fields(_ app: InstalledApp) -> [String?] {
        [app.name, app.bundleIdentifier]
    }

    /// The source name matches too, so "github" lists every app tracked through GitHub.
    private static func tracked(_ sources: [SourceCoverage], query: SearchQuery) -> [SourceCoverage] {
        sources.compactMap { source in
            let apps = query.filter(source.apps) { fields($0) + [source.source.coverageLabel] }
            return apps.isEmpty ? nil : SourceCoverage(source: source.source, apps: apps)
        }
    }
}

/// `.filterbar`: All / Needs attention / Tracked with counts, and "Showing N apps".
struct CoverageFilterBar: View {
    let report: CoverageReport
    let shownCount: Int
    @Binding var filter: CoverageFilter

    var body: some View {
        HStack(spacing: 10) {
            CoverageSegmented<CoverageFilter>(
                items: CoverageFilter.allCases.map {
                    .init(option: $0, title: $0.title, count: CoverageSections.count($0, in: report))
                },
                selection: filter,
                height: 24,
                horizontalPadding: 11
            ) { selected in withAnimation(Theme.Motion.content) { filter = selected } }
            Spacer(minLength: 0)
            Text(shownCount == 1 ? String(localized: "Showing 1 app") : String(localized: "Showing \(shownCount) apps"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
    }
}
