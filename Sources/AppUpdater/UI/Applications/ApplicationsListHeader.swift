import AppUpdaterCore
import SwiftUI

/// `.filterbar`: status segments on the left, Filters and Sort menus on the right.
struct ApplicationsFilterBar: View {
    @Binding var filter: AppListFilter
    @Binding var sort: AppListSort
    /// `""` any source, `"none"` no update source, else an `UpdateSourceKind` raw value.
    @Binding var sourceFilter: String
    @Binding var intelOnly: Bool
    let count: (AppListFilter) -> Int

    var body: some View {
        HStack(spacing: 8) {
            segments
            Spacer(minLength: 0)
            filtersMenu
            sortMenu
        }
        .padding(.leading, 28)
        .padding(.trailing, 20)
        .padding(.bottom, 10)
    }

    // MARK: Segments

    private var segments: some View {
        HStack(spacing: 0) {
            ForEach(AppListFilter.allCases) { option in
                Button { filter = option } label: { segment(option) }
                    .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.track))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Status filter"))
    }

    private func segment(_ option: AppListFilter) -> some View {
        let isOn = option == filter
        let value = count(option)
        let isAlert = option == .issues && value > 0
        return HStack(spacing: 5) {
            Text(option.title)
                .fontWeight(.medium)
                .foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            Text(verbatim: "\(value)")
                .fontWeight(isAlert ? .medium : .regular)
                .foregroundStyle(isAlert ? Theme.Palette.warning : (isOn ? Theme.Palette.textSecondary : Theme.Palette.textTertiary))
        }
        .font(.system(size: 12).monospacedDigit())
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background {
            if isOn {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Theme.Palette.control)
                    .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: Menus

    private var filtersMenu: some View {
        Menu {
            Picker("Update source", selection: $sourceFilter) {
                Text("Any source").tag("")
                ForEach(UpdateSourceKind.allCases, id: \.self) { kind in
                    Text(kind.displayName).tag(kind.rawValue)
                }
                Text("No update source").tag("none")
            }
            .pickerStyle(.inline)
            Divider()
            Toggle("Intel-only apps", isOn: $intelOnly)
        } label: {
            ApplicationsMenuLabel(symbol: "line.3.horizontal.decrease", title: filtersTitle)
        }
        .menuStyle(.button)
        .buttonStyle(.secondary(tint: isFiltering ? Theme.Palette.brand : Theme.Palette.textPrimary))
        .menuIndicator(.hidden)
        .controlSize(.small)
        .fixedSize()
        .help("Filter by update source or architecture")
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(AppListSort.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.inline)
        } label: {
            ApplicationsMenuLabel(symbol: "arrow.up.arrow.down", title: sort.title)
        }
        .menuStyle(.button)
        .buttonStyle(.secondary)
        .menuIndicator(.hidden)
        .controlSize(.small)
        .fixedSize()
        .help("Sort by")
    }

    private var isFiltering: Bool { !sourceFilter.isEmpty || intelOnly }

    private var filtersTitle: String {
        let source = UpdateSourceKind(rawValue: sourceFilter)?.displayName
            ?? (sourceFilter == "none" ? String(localized: "No source") : nil)
        switch (source, intelOnly) {
        case (nil, false): return String(localized: "Filters")
        case (let source?, false): return source
        case (nil, true): return String(localized: "Intel-only")
        case (let source?, true): return "\(source) · " + String(localized: "Intel-only")
        }
    }
}

/// `.btn` content: leading glyph, title and the small `.dd` chevron.
struct ApplicationsMenuLabel: View {
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11.5, weight: .medium))
            Text(title)
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Theme.Palette.textTertiary)
                .padding(.leading, -1)
        }
    }
}

/// `.athead`: sortable column titles over the list, with the "N shown" count when filtered.
struct ApplicationsColumnHeader: View {
    @Binding var sort: AppListSort
    /// Nil hides the count (nothing filtered).
    let shownCount: Int?

    var body: some View {
        HStack(spacing: AppListMetrics.gap) {
            column(.name)
                .padding(.leading, AppListMetrics.icon + AppListMetrics.gap)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Version")
                .frame(width: AppListMetrics.version, alignment: .leading)
            HStack(spacing: 10) {
                column(.status)
                column(.source, idleTint: Theme.Palette.textTertiary)
            }
            .frame(width: AppListMetrics.status, alignment: .leading)
            Group {
                if let shownCount {
                    Text("\(shownCount) shown")
                        .fontWeight(.regular)
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(width: AppListMetrics.actions, alignment: .trailing)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(Theme.Palette.textSecondary)
        .padding(.leading, AppListMetrics.leading)
        .padding(.trailing, AppListMetrics.trailing)
        .frame(height: 30)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .padding(.horizontal, 20)
    }

    private func column(_ option: AppListSort, idleTint: Color = Theme.Palette.textSecondary) -> some View {
        let isSorted = sort == option
        return Button { sort = option } label: {
            HStack(spacing: 3) {
                Text(option.title)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .opacity(isSorted ? 1 : 0)
            }
            .foregroundStyle(isSorted ? Theme.Palette.textPrimary : idleTint)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Sort by \(option.title)")
    }
}
