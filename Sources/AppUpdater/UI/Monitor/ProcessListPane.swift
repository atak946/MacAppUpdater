import MonitorCore
import SwiftUI

/// Callbacks of the Processes list, owned by `ProcessesView`.
struct ProcessListActions {
    let select: (String?) -> Void
    let toggleExpanded: (String) -> Void
    let quit: (ProcessGroup) -> Void
    let forceQuit: (ProcessGroup) -> Void
    let quitMember: (ProcessSnapshot) -> Void
    let forceQuitMember: (ProcessSnapshot) -> Void
    let toggleChip: (ProcessChip) -> Void
    let clearFilters: () -> Void
    let sort: (ProcessSortKey) -> Void
}

/// Demo `.list`: page head, filter bar, column header, rows (or skeleton / empty state) and the status bar.
struct ProcessListPane: View {
    let model: MonitorModel
    let query: ProcessListQuery
    @Binding var filter: ProcessFilter
    let actions: ProcessListActions

    @State private var hoveredID: String?
    @FocusState private var isListFocused: Bool

    private var isLoading: Bool { !model.hasProcessSample }

    var body: some View {
        VStack(spacing: 0) {
            ProcessPageHead(model: model)
            ProcessFilterBar(filter: $filter, chips: query.chips, counts: model.filterCounts, onToggleChip: actions.toggleChip)
            ProcessColumnHeader(sort: query.sort, onSort: actions.sort)
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            ProcessStatusBar(
                isLoading: isLoading, shown: model.visibleItems.count, sort: query.sort,
                isHolding: model.isOrderFrozen, isNarrowed: query.isNarrowed, onClear: actions.clearFilters
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProcessSkeletonRows()
        } else if model.visibleItems.isEmpty {
            ProcessEmptyResults(isNarrowed: query.isNarrowed, search: query.search, onClear: actions.clearFilters)
        } else {
            rows
        }
    }

    // MARK: Rows

    private var rows: some View {
        let items = model.visibleItems
        let selectedID = model.selection?.groupID
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Exactly one view per item: a variable number of views per element makes SwiftUI
                    // evaluate every row on each sample instead of only the visible ones.
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        VStack(spacing: 0) {
                            groupRow(item, showsSeparator: showsSeparator(at: index, in: items, selectedID: selectedID),
                                     isSelected: item.id == selectedID)
                            members(of: item)
                        }
                        .id(item.id)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.automatic)
            .focusable()
            .focused($isListFocused)
            .focusEffectDisabled()
            .onKeyPress(.downArrow) { move(by: 1, in: items, proxy: proxy) }
            .onKeyPress(.upArrow) { move(by: -1, in: items, proxy: proxy) }
            .onKeyPress(.rightArrow) { setExpanded(true) }
            .onKeyPress(.leftArrow) { setExpanded(false) }
            // Freeze the row order under the pointer so rows don't move while aiming at them.
            .onHover { model.isOrderFrozen = $0 }
        }
    }

    private func groupRow(_ item: ProcessListItem, showsSeparator: Bool, isSelected: Bool) -> some View {
        let group = item.group
        return ProcessGroupRow(
            item: item,
            icon: model.icon(for: group),
            sortKey: query.sort.key,
            isExpanded: model.expandedGroupIDs.contains(group.id),
            isSelected: isSelected,
            isHovered: hoveredID == group.id,
            showsSeparator: showsSeparator,
            canTerminate: model.canTerminate(group),
            onHover: { hovering in
                if hovering { hoveredID = group.id } else if hoveredID == group.id { hoveredID = nil }
            },
            onToggle: { actions.toggleExpanded(group.id) },
            onSelect: {
                isListFocused = true
                actions.select(isSelected ? nil : group.id)
            },
            onQuit: { actions.quit(group) },
            onForceQuit: { actions.forceQuit(group) }
        )
        .contextMenu { ProcessGroupMenu(model: model, group: group, actions: actions) }
    }

    @ViewBuilder
    private func members(of item: ProcessListItem) -> some View {
        if model.expandedGroupIDs.contains(item.id), item.members.count > 1 {
            let lastPID = item.members.last?.pid
            ForEach(item.members) { process in
                ProcessMemberRow(
                    process: process,
                    network: item.memberNetwork[process.pid],
                    isLast: process.pid == lastPID,
                    canTerminate: model.canTerminate(process),
                    onQuit: { actions.quitMember(process) },
                    onForceQuit: { actions.forceQuitMember(process) }
                )
                .contextMenu { ProcessMemberMenu(model: model, process: process, actions: actions) }
            }
        }
    }

    /// `.prow + .prow::before`, hidden around a hovered or selected row (`.mrow + .prow` keeps it).
    private func showsSeparator(at index: Int, in items: [ProcessListItem], selectedID: String?) -> Bool {
        guard index > 0 else { return false }
        let item = items[index]
        if item.id == hoveredID || item.id == selectedID { return false }
        let previous = items[index - 1]
        let previousShowsMembers = model.expandedGroupIDs.contains(previous.id) && previous.members.count > 1
        if !previousShowsMembers, previous.id == hoveredID || previous.id == selectedID { return false }
        return true
    }

    // MARK: Keyboard

    private func move(by step: Int, in items: [ProcessListItem], proxy: ScrollViewProxy) -> KeyPress.Result {
        guard !items.isEmpty else { return .ignored }
        let current = model.selection.flatMap { selection in items.firstIndex { $0.id == selection.groupID } }
        let next = current.map { min(max($0 + step, 0), items.count - 1) } ?? (step > 0 ? 0 : items.count - 1)
        let id = items[next].id
        actions.select(id)
        proxy.scrollTo(id)
        return .handled
    }

    private func setExpanded(_ isExpanded: Bool) -> KeyPress.Result {
        guard let selection = model.selection, selection.item.members.count > 1 else { return .ignored }
        model.setExpanded(selection.groupID, isExpanded)
        return .handled
    }
}

/// `.page-head` of the Processes list: title and the live machine summary.
private struct ProcessPageHead: View {
    let model: MonitorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Processes")
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.47)
                .foregroundStyle(Theme.Palette.textPrimary)
            summary
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .padding(.top, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 22, leading: 24, bottom: 14, trailing: 24))
    }

    private var summary: Text {
        guard model.hasProcessSample else { return Text("Reading processes…") }
        let count = bold("\(model.processList.count)")
        guard let snapshot = model.snapshot else { return Text("\(count) processes") }
        let cpu = bold(MonitorFormat.percent(snapshot.cpuUsage))
        let used = bold(MonitorFormat.bytes(snapshot.memory.usedBytes))
        let total = MonitorFormat.bytes(snapshot.memory.totalBytes)
        return Text("\(count) processes · CPU \(cpu) · \(used) of \(total) memory used")
    }

    /// `.page-head p b`: primary label, weight 500.
    private func bold(_ value: String) -> Text {
        Text(verbatim: value).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
    }
}

/// `.statusbar`: how many rows show and how they are sorted, the "order held" note and Clear filters.
private struct ProcessStatusBar: View {
    let isLoading: Bool
    let shown: Int
    let sort: ProcessSortOrder
    let isHolding: Bool
    let isNarrowed: Bool
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(summary)
            if isHolding && !isLoading {
                HStack(spacing: 4) {
                    Image(systemName: "pause").font(.system(size: 9.5, weight: .semibold))
                    Text("Order held while the pointer is over the list")
                }
                .foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer(minLength: 0)
            if isNarrowed && !isLoading {
                Button(action: onClear) {
                    Text("Clear filters").foregroundStyle(Theme.Palette.brand)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(Theme.Palette.textTertiary)
        .lineLimit(1)
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .frame(height: 30)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var summary: String {
        if isLoading { return String(localized: "Reading processes…") }
        let column = sort.key.statusName
        return sort.ascending
            ? String(localized: "\(shown) shown · sorted by \(column), lowest first")
            : String(localized: "\(shown) shown · sorted by \(column), highest first")
    }
}

private extension ProcessSortKey {
    /// Column name inside the status bar sentence ("sorted by memory").
    var statusName: String {
        switch self {
        case .name: String(localized: "sorted.name", defaultValue: "name", comment: "Status bar: sorted by name")
        case .pid: String(localized: "sorted.pid", defaultValue: "PID", comment: "Status bar: sorted by PID")
        case .ports: String(localized: "sorted.ports", defaultValue: "ports", comment: "Status bar: sorted by ports")
        case .cpu: String(localized: "sorted.cpu", defaultValue: "CPU", comment: "Status bar: sorted by CPU")
        case .memory: String(localized: "sorted.memory", defaultValue: "memory", comment: "Status bar: sorted by memory")
        case .network: String(localized: "sorted.network", defaultValue: "network", comment: "Status bar: sorted by network")
        case .threads: String(localized: "sorted.threads", defaultValue: "threads", comment: "Status bar: sorted by threads")
        }
    }
}
