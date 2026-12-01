import AppUpdaterCore
import SwiftUI

/// `.page-head`: "Insights" and one summary line. Counts stay library-wide while searching;
/// critical warnings are the only words in color.
struct InsightsHeadline: View {
    let content: InsightsPageContent

    var body: some View {
        DemoPageHead(title: String(localized: "Insights"), summary: Text(summary))
    }

    private var summary: AttributedString {
        let report = content.fullReport
        let size = InsightsStyle.bytes(report.totalSizeInBytes)
        var text = Self.emphasized(String(localized: "**\(report.totalApps) apps** use **\(size)** on disk."))
        text.append(AttributedString(" "))
        let active = content.libraryActive.count
        let critical = content.libraryCriticalCount
        let others = active - critical
        guard active > 0 else {
            text.append(AttributedString(String(localized: "No active warnings.")))
            return text
        }
        if critical > 0 {
            var red = AttributedString(critical == 1
                ? String(localized: "1 warning is critical")
                : String(localized: "\(critical) warnings are critical"))
            red.foregroundColor = Theme.Palette.danger
            red.font = Font.system(size: 13.5, weight: .medium)
            text.append(red)
            if others > 0 { text.append(AttributedString(String(localized: ", \(others) more to review"))) }
        } else {
            text.append(AttributedString(others == 1
                ? String(localized: "1 warning to review")
                : String(localized: "\(others) warnings to review")))
        }
        text.append(AttributedString("."))
        return text
    }

    /// Markdown `**bold**` runs become the demo's `p b`: medium weight in the primary label color.
    private static func emphasized(_ markdown: String) -> AttributedString {
        guard var text = try? AttributedString(markdown: markdown) else { return AttributedString(markdown) }
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].inlinePresentationIntent = nil
            text[run.range].font = Font.system(size: 13.5, weight: .medium)
            text[run.range].foregroundColor = Theme.Palette.textPrimary
        }
        return text
    }
}

/// Scroll targets of the glance cells and the toolbar-free jumps.
enum InsightsAnchor {
    static let warnings = "insights.warnings"
    static let largest = "insights.largest"
    static let unused = "insights.unused"
    static let intel = "insights.intel"
}

/// `.glance`: four cells in one card, each jumping to its section.
struct InsightsGlance: View {
    let content: InsightsPageContent
    let onJump: (String) -> Void

    var body: some View {
        let report = content.fullReport
        let active = content.libraryActive.count
        let critical = content.libraryCriticalCount
        HStack(spacing: 0) {
            cell(String(localized: "Applications"), value: report.totalApps, unit: InsightsFormat.appsWord(report.totalApps),
                 detail: String(localized: "\(InsightsStyle.bytes(report.totalSizeInBytes)) on disk"), anchor: InsightsAnchor.largest)
            divider
            cell(String(localized: "Warnings"), value: active, unit: String(localized: "active"),
                 detail: warningsDetail(active: active, critical: critical), isAlert: critical > 0, anchor: InsightsAnchor.warnings)
            divider
            cell(String(localized: "Unused 90+ days"), value: report.unusedApps.count, unit: InsightsFormat.appsWord(report.unusedApps.count),
                 detail: String(localized: "\(InsightsStyle.bytes(content.unusedBytes)) to reclaim"), anchor: InsightsAnchor.unused)
            divider
            cell(String(localized: "Intel-only"), value: report.intelOnlyApps.count, unit: InsightsFormat.appsWord(report.intelOnlyApps.count),
                 detail: String(localized: "Run through Rosetta 2"), anchor: InsightsAnchor.intel)
        }
        .fixedSize(horizontal: false, vertical: true)
        .demoCard()
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    private var divider: some View {
        Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5)
    }

    private func warningsDetail(active: Int, critical: Int) -> String {
        if critical > 0 { return String(localized: "\(critical) critical — start here") }
        return active > 0 ? String(localized: "Nothing critical") : String(localized: "All clear")
    }

    private func cell(
        _ title: String, value: Int, unit: String, detail: String, isAlert: Bool = false, anchor: String
    ) -> some View {
        GlanceCell(title: title, value: value, unit: unit, detail: detail, isAlert: isAlert) { onJump(anchor) }
    }
}

private struct GlanceCell: View {
    let title: String
    let value: Int
    let unit: String
    let detail: String
    let isAlert: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Text(title)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .opacity(isHovered ? 1 : 0)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(value)")
                        .font(.system(size: 19, weight: .semibold).monospacedDigit())
                        .tracking(-0.28)
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text(unit)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
                .padding(.top, 1)
                Text(detail)
                    .font(.system(size: 11.5, weight: isAlert ? .medium : .regular))
                    .foregroundStyle(isAlert ? Theme.Palette.danger : Theme.Palette.textTertiary)
                    .lineLimit(1)
            }
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 11, trailing: 14))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isHovered ? Theme.Palette.hoverFill : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
        .accessibilityElement(children: .combine)
    }
}
