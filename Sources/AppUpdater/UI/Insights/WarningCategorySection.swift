import AppUpdaterCore
import SwiftUI

/// Warnings of one category, ready to display: highest severity first.
struct WarningCategoryGroup: Identifiable {
    var id: WarningCategory { category }
    let category: WarningCategory
    let severity: WarningSeverity
    let entries: [AppWarningEntry]

    /// Groups `entries` by category, most severe group first, then the largest.
    static func make(from entries: [AppWarningEntry]) -> [WarningCategoryGroup] {
        Dictionary(grouping: entries) { $0.warning.kind.category }
            .map { category, entries in
                WarningCategoryGroup(
                    category: category,
                    severity: entries.map(\.warning.severity).max() ?? .info,
                    entries: entries.sorted { $0.app.name.localizedCaseInsensitiveCompare($1.app.name) == .orderedAscending }
                )
            }
            .sorted { lhs, rhs in
                if lhs.severity != rhs.severity { return lhs.severity > rhs.severity }
                if lhs.entries.count != rhs.entries.count { return lhs.entries.count > rhs.entries.count }
                return lhs.category.rawValue < rhs.category.rawValue
            }
    }
}

/// `.wsec`: a kind's header (severity glyph, title, count, one-line summary, hide-kind on hover,
/// chevron) above a card of warning rows. Clicking the header folds it; a hidden kind stays as a
/// dimmed header with "Show This Kind".
struct WarningCategorySection: View {
    let group: WarningCategoryGroup
    let isCollapsed: Bool
    let isHidden: Bool
    let isDismissed: (AppWarningEntry) -> Bool
    let selection: String?
    let actions: WarningRowActions

    @State private var isHovered = false

    private var copy: WarningCategoryCopy { group.category.copy }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            header
            if !isCollapsed && !isHidden {
                rows.transition(.opacity)
            }
        }
    }

    /// `.sec-h`: 30 pt, padding 0 4 0 6, gap 8.
    private var header: some View {
        HStack(spacing: 8) {
            Group {
                Image(systemName: InsightsStyle.outlineSymbol(for: group.severity))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(group.severity == .info ? Theme.Palette.textTertiary : InsightsStyle.tint(for: group.severity))
                    .frame(width: 14, height: 14)
                    .help(InsightsStyle.label(for: group.severity))
                    .accessibilityLabel(InsightsStyle.label(for: group.severity))
                Text(copy.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                Text("\(group.entries.count)")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
                Text(copy.summary)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .opacity(isHidden ? 0.55 : 1)
            controls
        }
        .padding(.leading, 6)
        .padding(.trailing, 4)
        .frame(height: 30)
        .contentShape(Rectangle())
        .onTapGesture { actions.toggleCollapsed(group) }
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var controls: some View {
        if isHidden {
            Button(String(localized: "Show This Kind")) { actions.showCategory(group.category) }
                .buttonStyle(.secondary)
                .controlSize(.small)
        } else {
            Button { actions.hideCategory(group.category) } label: {
                Image(systemName: "eye.slash").font(.system(size: 13))
            }
            .buttonStyle(WarningIconButtonStyle())
            .help(String(localized: "Hide every “\(copy.title)” warning"))
            .opacity(isHovered ? 1 : 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(width: 12, height: 12)
                .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                .help(isCollapsed ? String(localized: "Expand") : String(localized: "Collapse"))
        }
    }

    /// `.wcard`: rows separated from x = 58.
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                let isSelected = selection == entry.id
                let previousSelected = index > 0 && selection == group.entries[index - 1].id
                if index > 0 {
                    DemoRowSeparator(leading: 58).opacity(isSelected || previousSelected ? 0 : 1)
                }
                WarningRow(entry: entry, isSelected: isSelected, isDismissed: isDismissed(entry), actions: actions)
                    .id(entry.id)
            }
        }
        .demoCard()
    }
}
