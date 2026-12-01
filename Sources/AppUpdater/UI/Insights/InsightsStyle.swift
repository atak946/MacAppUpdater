import AppKit
import AppUpdaterCore
import SwiftUI

/// Insights-specific helpers layered on the shared `Theme` tokens so every dashboard subview
/// (and the screens that borrow from it) speaks the same visual language.
enum InsightsStyle {
    static let accent = Theme.Palette.brand
    static let pagePadding: CGFloat = Theme.Spacing.page
    static let sectionSpacing: CGFloat = Theme.Spacing.xxl
    static let cornerRadius: CGFloat = Theme.Radius.l
    /// Horizontal inset of rows and headers inside a table card.
    static let rowInset: CGFloat = 16
    /// App icon size in table rows.
    static let iconSize: CGFloat = 32
    /// Divider inset so separators start after the icon.
    static let dividerInset: CGFloat = rowInset + iconSize + Theme.Spacing.m

    static func color(for severity: WarningSeverity) -> Color {
        switch severity {
        case .critical: Theme.Palette.danger
        case .warning: Theme.Palette.warning
        case .info: Theme.Palette.info
        }
    }

    static func symbol(for severity: WarningSeverity) -> String {
        switch severity {
        case .critical: "exclamationmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    /// Severity wording for the Insights page: "Attention" reads better than "Warning" inside a warnings list.
    static func label(for severity: WarningSeverity) -> String {
        switch severity {
        case .critical: String(localized: "Critical")
        case .warning: String(localized: "Attention")
        case .info: String(localized: "Info")
        }
    }

    static func bytes(_ value: Int64?) -> String {
        value.map { $0.formatted(.byteCount(style: .file)) } ?? "—"
    }

    static func icon(for app: InstalledApp) -> NSImage {
        NSWorkspace.shared.icon(forFile: app.url.path)
    }
}

/// Group header in the Updates-page style: 13pt title, quiet count, optional hint and trailing text.
struct InsightsGroupHeader: View {
    let title: String
    var count: Int?
    var hint: String?
    var trailing: String?
    var symbol: String?
    var tint: Color = Theme.Palette.textSecondary

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            if let count {
                Text("\(count)")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            if let hint {
                Text(hint)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: Theme.Spacing.s)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .padding(.horizontal, InsightsStyle.rowInset)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A page group: header above one flat raised card holding the rows.
struct InsightsCard<Content: View>: View {
    let title: String
    var count: Int?
    var hint: String?
    var trailing: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            InsightsGroupHeader(title: title, count: count, hint: hint, trailing: trailing)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous))
                .surface(.raised, radius: Theme.Radius.l)
        }
    }
}

/// 28pt column-header row at the top of a table card (11pt medium, tertiary).
struct InsightsColumnHeader<Columns: View>: View {
    @ViewBuilder var columns: Columns

    var body: some View {
        HStack(spacing: Theme.Spacing.m) { columns }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.Palette.textTertiary)
            .padding(.horizontal, InsightsStyle.rowInset)
            .frame(height: 28)
            .overlay(alignment: .bottom) { GlassDivider() }
    }
}

/// Quiet "all clear" line used inside a card when a list has nothing to show.
struct InsightsAllClear: View {
    let message: String

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.Palette.success)
                .accessibilityHidden(true)
            Text(message)
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .font(.system(size: 13))
        .padding(.vertical, Theme.Spacing.m)
        .padding(.horizontal, InsightsStyle.rowInset)
    }
}

/// Tappable single-line table row: 32pt icon, name over a quiet subline, right-aligned value.
struct InsightsAppRow: View {
    let app: InstalledApp
    let detail: String
    var subline: String?
    let onSelect: (InstalledApp) -> Void

    @State private var isHovered = false

    var body: some View {
        Button { onSelect(app) } label: {
            HStack(spacing: Theme.Spacing.m) {
                Image(nsImage: InsightsStyle.icon(for: app))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: InsightsStyle.iconSize, height: InsightsStyle.iconSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    if let subline {
                        Text(subline)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: Theme.Spacing.s)
                Text(detail)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .opacity(isHovered ? 1 : 0)
            }
            .padding(.horizontal, InsightsStyle.rowInset)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
            .background(isHovered ? Theme.Palette.hoverFill : .clear)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
    }
}

// MARK: - Premium Mac (docs/ideas/ui-redesign/pages/insights.html)

extension InsightsStyle {
    /// Demo severity colors: red = critical, amber = attention, neutral = info.
    static func tint(for severity: WarningSeverity) -> Color {
        switch severity {
        case .critical: Theme.Palette.danger
        case .warning: Theme.Palette.warning
        case .info: Theme.Palette.textSecondary
        }
    }

    /// `.sevi`: outline glyph in front of a group title and inside the inspector badge.
    static func outlineSymbol(for severity: WarningSeverity) -> String {
        switch severity {
        case .critical: "exclamationmark.circle"
        case .warning: "exclamationmark.triangle"
        case .info: "info.circle"
        }
    }

    /// `.badge-s` glyph on an app icon.
    static func badgeSymbol(for severity: WarningSeverity) -> String {
        severity == .info ? "info" : "exclamationmark"
    }

    /// `.badge-s` fill.
    static func badgeFill(for severity: WarningSeverity) -> Color {
        switch severity {
        case .critical: Theme.Palette.danger
        case .warning: Theme.Palette.warning
        case .info: Theme.Palette.textTertiary
        }
    }
}

/// Dates and counts worded like the demo ("Today", "May 4", "Nov 2025").
enum InsightsFormat {
    /// "Today", "Yesterday", "May 4" this year, "Nov 2025" before.
    static func shortDay(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        if let relative = relativeDay(date, now: now) { return relative }
        let calendar = Calendar.current
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).year())
    }

    /// "Today", "Yesterday", "May 4" this year, "Nov 15, 2025" before.
    static func longDay(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        if let relative = relativeDay(date, now: now) { return relative }
        let calendar = Calendar.current
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// "app" or "apps" after a count.
    static func appsWord(_ count: Int) -> String {
        count == 1 ? String(localized: "app") : String(localized: "apps")
    }

    /// Share of the library: "20%", or "<1%" for a sliver.
    static func share(_ bytes: Int64?, of total: Int64) -> String {
        guard total > 0, let bytes else { return "—" }
        let percent = Int((Double(bytes) / Double(total) * 100).rounded())
        return percent < 1 ? "<1%" : "\(percent)%"
    }

    private static func relativeDay(_ date: Date, now: Date) -> String? {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "Today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Yesterday")
        }
        return nil
    }
}
