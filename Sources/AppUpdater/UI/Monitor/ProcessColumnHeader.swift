import SwiftUI

/// `.phead`: 30 pt sortable column titles aligned with `ProcessGroupRow`, hairlines above and below.
/// Click to sort, click again to flip the direction; only the sorted column shows its chevron.
struct ProcessColumnHeader: View {
    let sort: ProcessSortOrder
    let onSort: (ProcessSortKey) -> Void

    var body: some View {
        HStack(spacing: ProcessListMetrics.gap) {
            Color.clear.frame(width: ProcessListMetrics.disclosure + ProcessListMetrics.gap + ProcessListMetrics.icon, height: 1)
            HStack(spacing: 6) {
                column(.name)
                Text(verbatim: "·").foregroundStyle(Theme.Palette.textTertiary.opacity(0.6))
                column(.pid)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            column(.ports).frame(width: ProcessListMetrics.ports, alignment: .leading)
            column(.cpu).frame(width: ProcessListMetrics.cpu, alignment: .trailing)
            column(.memory).frame(width: ProcessListMetrics.memory, alignment: .trailing)
            column(.network).frame(width: ProcessListMetrics.network, alignment: .trailing)
            column(.threads).frame(width: ProcessListMetrics.threads, alignment: .trailing)
            Color.clear.frame(width: ProcessListMetrics.actions, height: 1)
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.leading, ProcessListMetrics.leading)
        .padding(.trailing, ProcessListMetrics.trailing)
        .frame(height: 30)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private func column(_ key: ProcessSortKey) -> some View {
        SortColumnButton(
            title: key.columnTitle,
            helpTitle: key.title,
            isActive: sort.key == key,
            ascending: sort.ascending,
            action: { onSort(key) }
        )
    }
}

/// One clickable column title; the active one is 600 in the primary label with a direction chevron.
private struct SortColumnButton: View {
    let title: String
    let helpTitle: String
    let isActive: Bool
    let ascending: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(title)
                Image(systemName: ascending ? "chevron.up" : "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .opacity(isActive ? 1 : 0)
            }
            .font(.system(size: 11, weight: isActive ? .semibold : .medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(String(localized: "Sort by \(helpTitle)"))
        .accessibilityLabel(Text("Sort by \(helpTitle)"))
        .accessibilityValue(isActive ? Text(ascending ? LocalizedStringKey("Ascending") : LocalizedStringKey("Descending")) : Text(verbatim: ""))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var color: Color {
        if isActive { return Theme.Palette.textPrimary }
        return isHovered ? Theme.Palette.textSecondary : Theme.Palette.textTertiary
    }
}
