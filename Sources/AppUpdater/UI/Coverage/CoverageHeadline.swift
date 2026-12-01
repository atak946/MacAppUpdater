import AppUpdaterCore
import SwiftUI

/// The page head's one-line summary (`[data-cv-sum]`).
enum CoverageSummary {
    static let size: CGFloat = 13.5

    static func text(for report: CoverageReport) -> Text {
        let first = CoverageMarkdown.attributed(
            String(localized: "**\(report.trackedCount) of \(report.totalApps) apps** are updated automatically."),
            size: size
        )
        let pending = report.notUpdatedCount
        if pending == 0, report.failed.isEmpty {
            let clear = CoverageMarkdown.attributed(
                String(localized: "**Every app has a working update source.**"), size: size, emphasis: Theme.Palette.success
            )
            return Text(first) + Text(verbatim: " ") + Text(clear)
        }
        let verdict = pending == 1
            ? String(localized: "**1 is never checked for updates** — review it below to fix or ignore it.")
            : String(localized: "**\(pending) are never checked for updates** — review them below to fix or ignore them.")
        let tail = pending == 0
            ? CoverageMarkdown.attributed(
                String(localized: "Every app has an update source, but some checks reported errors."), size: size
            )
            : CoverageMarkdown.attributed(verdict, size: size, emphasis: Theme.Palette.warning)
        return Text(first) + Text(verbatim: " ") + Text(tail)
    }

    static func loading(appCount: Int) -> Text {
        Text("Matching \(appCount) apps against Sparkle, Homebrew, GitHub and the App Store…")
    }
}

/// `.cv-hero`: tracked percentage, the status split as a meter with a clickable legend, and the
/// per-source counts underneath.
struct CoverageHero: View {
    let report: CoverageReport
    let checkedLabel: String?
    let sources: [SourceCoverage]
    let onFilter: (CoverageFilter) -> Void
    let onShowExcluded: () -> Void
    let onSource: (UpdateSourceKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            CoverageMeter(segments: segments).padding(.leading, 18).padding(.trailing, 14)
            legend
            sourceLine
        }
        .demoCard()
        .padding(.horizontal, 28)
        .padding(.bottom, 22)
    }

    private var top: some View {
        HStack(spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(verbatim: "\(report.trackedPercentage)")
                        .font(.system(size: 30, weight: .semibold).monospacedDigit())
                        .tracking(-0.66)
                    Text(verbatim: "%").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.Palette.textSecondary)
                }
                .foregroundStyle(Theme.Palette.textPrimary)
                Text("of your apps update automatically")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if report.notUpdatedCount > 0 {
                Button(String(localized: "Review \(report.notUpdatedCount)")) { onFilter(.attention) }
                    .buttonStyle(.secondary)
                    .controlSize(.small)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 12, trailing: 14))
    }

    private var legend: some View {
        HStack(spacing: 2) {
            CoverageLegendButton(value: report.trackedCount, label: String(localized: "tracked"), tint: Theme.Palette.brand) {
                onFilter(.tracked)
            }
            if !report.untracked.isEmpty {
                CoverageLegendButton(value: report.untracked.count, label: String(localized: "no source"),
                                     tint: Theme.Palette.warning) { onFilter(.attention) }
            }
            // Only failures nothing else covers, so the legend adds up to the app total.
            if !report.blockedChecks.isEmpty {
                CoverageLegendButton(value: report.blockedChecks.count, label: String(localized: "check failed"),
                                     tint: Theme.Palette.danger) { onFilter(.attention) }
            }
            if report.ignoredCount > 0 {
                CoverageLegendButton(value: report.ignoredCount, label: String(localized: "ignored"),
                                     tint: Theme.Palette.ramp[5], action: onShowExcluded)
                    .help(String(localized: "Manage in Excluded"))
            }
            Spacer(minLength: 8)
            if let checkedLabel {
                Text(checkedLabel)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
                    .padding(.trailing, 2)
            }
        }
        .padding(EdgeInsets(top: 8, leading: 9, bottom: 0, trailing: 14))
    }

    private var sourceLine: some View {
        HStack(spacing: 0) {
            ForEach(sources) { source in
                CoverageSourceChip(kind: source.source, count: source.apps.count) { onSource(source.source) }
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 7, leading: 12, bottom: 8, trailing: 12))
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .padding(.top, 10)
        .accessibilityLabel(String(localized: "Tracked by source"))
    }

    private var segments: [CoverageMeter.Segment] {
        [
            .init(value: report.trackedCount, tint: Theme.Palette.brand),
            .init(value: report.untracked.count, tint: Theme.Palette.warning),
            .init(value: report.blockedChecks.count, tint: Theme.Palette.danger),
            .init(value: report.ignoredCount, tint: Theme.Palette.ramp[5]),
        ]
    }
}

/// The hero while the first check runs (`state=loading`).
struct CoverageLoadingHero: View {
    let appCount: Int
    var progress: CheckProgress?

    /// "23 of 48 apps" while sources answer; the app count before the first answer.
    private var progressText: String {
        guard let progress, progress.total > 0 else { return String(localized: "\(appCount) apps") }
        return String(localized: "\(progress.checked) of \(progress.total) apps")
    }

    /// `.meter.loading`: answered apps in a quiet grey, the rest left as track.
    private var segments: [CoverageMeter.Segment] {
        guard let progress, progress.total > 0 else { return [] }
        return [
            .init(value: progress.checked, tint: Theme.Palette.textTertiary),
            .init(value: progress.total - progress.checked, tint: .clear),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Checking sources…").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text(verbatim: progressText).font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                        .monospacedDigit()
                }
            }
            .padding(EdgeInsets(top: 16, leading: 18, bottom: 12, trailing: 14))
            CoverageMeter(segments: segments)
                .animation(Theme.Motion.content, value: progress)
                .padding(.leading, 18).padding(.trailing, 14)
            Text("Results appear as each source answers")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(height: 26)
                .padding(EdgeInsets(top: 8, leading: 18, bottom: 12, trailing: 14))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .demoCard()
        .padding(.horizontal, 28)
        .padding(.bottom, 22)
    }
}

/// `.meter`: 8 pt segmented bar; each segment's width is its share, at least 4 pt.
struct CoverageMeter: View {
    struct Segment {
        let value: Int
        let tint: Color
    }

    let segments: [Segment]

    private static let height: CGFloat = 8
    private static let gap: CGFloat = 2
    private static let minimum: CGFloat = 4

    var body: some View {
        let visible = segments.filter { $0.value > 0 }
        let total = max(visible.reduce(0) { $0 + $1.value }, 1)
        GeometryReader { proxy in
            let available = proxy.size.width - Self.gap * CGFloat(max(visible.count - 1, 0))
            HStack(spacing: Self.gap) {
                ForEach(Array(visible.enumerated()), id: \.offset) { _, segment in
                    Rectangle()
                        .fill(segment.tint)
                        .frame(width: max(available * CGFloat(segment.value) / CGFloat(total), Self.minimum))
                }
            }
        }
        .frame(height: Self.height)
        .background(Theme.Palette.track)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// `.lg`: "● 41 tracked" legend entry.
private struct CoverageLegendButton: View {
    let value: Int
    let label: String
    let tint: Color
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 7, height: 7)
                (Text(value.formatted()).fontWeight(.semibold).foregroundColor(Theme.Palette.textPrimary)
                    + Text(verbatim: " ") + Text(label))
                    .font(.system(size: 12.5).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
    }
}

/// `.chip-src`: "✦ Sparkle 11"; scrolls to that source's group.
private struct CoverageSourceChip: View {
    let kind: UpdateSourceKind
    let count: Int
    let onSelect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 5) {
                Image(systemName: kind.coverageSymbol)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Palette.textTertiary)
                Text(kind.coverageLabel).foregroundStyle(Theme.Palette.textSecondary)
                Text(count.formatted()).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
            }
            .font(.system(size: 12).monospacedDigit())
            .padding(.horizontal, 6)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(kind.coverageDescription)
    }
}
