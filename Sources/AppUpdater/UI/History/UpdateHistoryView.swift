import AppKit
import AppUpdaterCore
import SwiftUI

/// History screen (docs/ideas/ui-redesign/pages/history.html): a summary line, activity for the period,
/// outcome and period filters, events grouped by day in table cards, and an inspector for the selected
/// event. Stateless with respect to storage: the caller passes entries and handles actions.
struct UpdateHistoryView: View {
    let entries: [UpdateHistoryEntry]
    let onClear: () -> Void
    /// Optional: reveal or open the app an entry refers to.
    var onSelect: ((UpdateHistoryEntry) -> Void)?
    /// Retry, skip, revert and icons; see `UpdatesViewModel.historyPageActions()`.
    var actions = HistoryPageActions(appURL: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) })

    @State private var search = ""
    @AppStorage("history.outcomeFilter") private var outcome: HistoryOutcomeFilter = .all
    @AppStorage("history.period.v2") private var period: HistoryPeriod = .lastMonth
    @State private var isConfirmingClear = false
    @State private var showsInspector = true
    @State private var selection: UpdateHistoryEntry.ID?
    @State private var hovered: UpdateHistoryEntry.ID?
    @FocusState private var isListFocused: Bool

    private static let inspectorWidth: CGFloat = 276

    private var content: HistoryPageContent {
        HistoryPageContent(entries: entries, outcome: outcome, period: period, search: search)
    }

    var body: some View {
        let page = content
        let selected = resolvedSelection(page)
        HStack(spacing: 0) {
            list(page, selected: selected)
            if showsInspector, let selected {
                HistoryInspector(entry: selected, isWaiting: page.isStillWaiting(selected), actions: actions, onShowApp: onSelect)
                    .frame(width: Self.inspectorWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: showsInspector)
        .background(Theme.Palette.canvas)
        .windowToolbar {
            HistoryToolbar(search: $search, showsInspector: $showsInspector, canClear: !entries.isEmpty) {
                isConfirmingClear = true
            }
        }
        .alert("Clear the update history?", isPresented: $isConfirmingClear) {
            Button("Clear History", role: .destructive, action: onClear)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All \(entries.count) recorded updates, failures and rollbacks are removed. Backups of previous versions are not affected.")
        }
    }

    // MARK: List

    private func list(_ page: HistoryPageContent, selected: UpdateHistoryEntry?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    DemoPageHead(title: String(localized: "History"), summary: HistorySummary(content: page).text)
                    if entries.isEmpty {
                        HistoryEmptyView(kind: .noHistory, onAction: actions.goToUpdates)
                    } else {
                        HistoryActivityCard(content: page)
                        HistoryFilterBar(content: page, outcome: $outcome, period: $period)
                        if page.sections.isEmpty {
                            noMatch(page)
                        } else {
                            ForEach(page.sections) { day in
                                Section { dayCard(day, page: page, selected: selected) } header: { dayHeader(day) }
                            }
                            older(page)
                        }
                    }
                }
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .focusable()
            .focused($isListFocused)
            .focusEffectDisabled()
            .onKeyPress(.downArrow) { move(by: 1, page: page, proxy: proxy) }
            .onKeyPress(.upArrow) { move(by: -1, page: page, proxy: proxy) }
            .onKeyPress(.return) {
                guard let selected, let onSelect else { return .ignored }
                onSelect(selected)
                return .handled
            }
        }
    }

    /// `.day-h`: sticky "Today 3 Tuesday, December 1 · 1 failed".
    private func dayHeader(_ day: HistoryDay) -> some View {
        let calendar = Calendar.current
        let isRecent = calendar.isDateInToday(day.day) || calendar.isDateInYesterday(day.day)
        let failed = day.entries.count(where: HistoryPageContent.isFailure)
        let rolledBack = day.entries.count { $0.outcome == .rolledBack }
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(HistoryDates.title(for: day.day)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Text(verbatim: "\(day.entries.count)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Palette.textTertiary)
            if isRecent {
                Text(HistoryDates.longDate(day.day)).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
            }
            if failed > 0 || rolledBack > 0 {
                dayHint(failed: failed, rolledBack: rolledBack).font(.system(size: 12))
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 9, leading: 30, bottom: 8, trailing: 30))
        .background(Theme.Palette.canvas)
    }

    private func dayHint(failed: Int, rolledBack: Int) -> Text {
        var text = Text(verbatim: "· ").foregroundStyle(Theme.Palette.textTertiary)
        if failed > 0 { text = text + Text("\(failed) failed").foregroundStyle(Theme.Palette.danger) }
        if failed > 0, rolledBack > 0 { text = text + Text(verbatim: " · ").foregroundStyle(Theme.Palette.textTertiary) }
        if rolledBack > 0 { text = text + Text("\(rolledBack) rolled back").foregroundStyle(Theme.Palette.warning) }
        return text
    }

    private func dayCard(_ day: HistoryDay, page: HistoryPageContent, selected: UpdateHistoryEntry?) -> some View {
        let quiet: (UpdateHistoryEntry) -> Bool = { $0.id == hovered || $0.id == selected?.id }
        return VStack(spacing: 0) {
            HistoryColumnHeader()
            ForEach(Array(day.entries.enumerated()), id: \.element.id) { index, entry in
                HistoryRow(
                    entry: entry, isSelected: entry.id == selected?.id, isHovered: entry.id == hovered,
                    isWaiting: page.isStillWaiting(entry), actions: actions, onShowApp: onSelect
                )
                .id(entry.id)
                .onHover { inside in
                    if inside { hovered = entry.id } else if hovered == entry.id { hovered = nil }
                }
                .onTapGesture { select(entry) }
                .simultaneousGesture(TapGesture(count: 2).onEnded { onSelect?(entry) })
                .overlay(alignment: .top) {
                    if index > 0, !quiet(entry), !quiet(day.entries[index - 1]) {
                        DemoRowSeparator(leading: HistoryTableMetrics.dividerInset)
                    }
                }
            }
        }
        .demoCard()
        .padding(.horizontal, 28)
        .padding(.bottom, 20)
    }

    /// `.older`: events before the period, one click away.
    @ViewBuilder
    private func older(_ page: HistoryPageContent) -> some View {
        if page.olderCount > 0, let wider = period.wider {
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath")
                Text(page.olderCount == 1 ? String(localized: "1 more event earlier") : String(localized: "\(page.olderCount) more events earlier"))
                DemoLinkButton(title: String(localized: "Show older")) { period = wider }
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.Palette.textTertiary)
            .frame(maxWidth: .infinity)
            .padding(12)
            .padding(.horizontal, 28)
            .padding(.top, 6)
        }
    }

    private func noMatch(_ page: HistoryPageContent) -> some View {
        HistoryEmptyView(
            kind: .noMatch(search: search, period: period),
            onAction: period == .allTime ? nil : { period = .allTime }
        )
        .demoCard()
        .padding(.horizontal, 28)
    }

    // MARK: Selection

    /// The stored selection while it is on screen, otherwise the first failure still waiting, else the newest event.
    private func resolvedSelection(_ page: HistoryPageContent) -> UpdateHistoryEntry? {
        let visible = page.visible
        if let selection, let entry = visible.first(where: { $0.id == selection }) { return entry }
        return visible.first(where: page.isStillWaiting) ?? visible.first
    }

    private func select(_ entry: UpdateHistoryEntry) {
        selection = entry.id
        isListFocused = true
    }

    private func move(by step: Int, page: HistoryPageContent, proxy: ScrollViewProxy) -> KeyPress.Result {
        let rows = page.sections.flatMap(\.entries)
        guard !rows.isEmpty else { return .ignored }
        let current = resolvedSelection(page).flatMap { entry in rows.firstIndex { $0.id == entry.id } } ?? 0
        let next = rows[min(max(current + step, 0), rows.count - 1)]
        selection = next.id
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next.id, anchor: .center) }
        return .handled
    }
}

/// The page's toolbar: search, Clear History… and the inspector toggle (⌥⌘I).
private struct HistoryToolbar: View {
    @Binding var search: String
    @Binding var showsInspector: Bool
    let canClear: Bool
    let onClear: () -> Void

    var body: some View {
        GlassSearchField(prompt: String(localized: "Search history"), text: $search, width: 220)
        Button(action: onClear) { Image(systemName: "trash") }
            .buttonStyle(IconButtonStyle())
            .disabled(!canClear)
            .help("Clear History…")
        Button { showsInspector.toggle() } label: { Image(systemName: "sidebar.right") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("i", modifiers: [.option, .command])
            .help(showsInspector ? "Hide inspector (⌥⌘I)" : "Show inspector (⌥⌘I)")
            .padding(.leading, 4)
    }
}

/// Narrows the history by what happened.
enum HistoryOutcomeFilter: String, CaseIterable, Hashable {
    case all, succeeded, failed, rolledBack

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .succeeded: String(localized: "Updated")
        case .failed: String(localized: "Failed")
        case .rolledBack: String(localized: "Rolled back")
        }
    }

    func includes(_ entry: UpdateHistoryEntry) -> Bool {
        switch (self, entry.outcome) {
        case (.all, _), (.succeeded, .succeeded), (.failed, .failed), (.rolledBack, .rolledBack): true
        default: false
        }
    }
}

/// Narrows the history to recent events.
enum HistoryPeriod: String, CaseIterable, Hashable {
    case allTime, lastWeek, lastMonth, lastYear

    var title: String {
        switch self {
        case .allTime: String(localized: "All time")
        case .lastWeek: String(localized: "Last 7 days")
        case .lastMonth: String(localized: "Last 30 days")
        case .lastYear: String(localized: "Last 12 months")
        }
    }

    /// The next longer period, for "Show older".
    var wider: HistoryPeriod? {
        switch self {
        case .lastWeek: .lastMonth
        case .lastMonth: .lastYear
        case .lastYear: .allTime
        case .allTime: nil
        }
    }

    /// Oldest date still shown, or nil for no limit.
    func cutoff(from now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .allTime: nil
        case .lastWeek: calendar.date(byAdding: .day, value: -7, to: now)
        case .lastMonth: calendar.date(byAdding: .day, value: -30, to: now)
        case .lastYear: calendar.date(byAdding: .month, value: -12, to: now)
        }
    }
}

#Preview {
    UpdateHistoryView(
        entries: [
            UpdateHistoryEntry(bundleID: "com.example.a", appName: "Alpha", fromVersion: "1.0",
                               toVersion: "1.1", source: .sparkle, outcome: .succeeded),
            UpdateHistoryEntry(bundleID: "com.example.b", appName: "Beta", fromVersion: "2.0",
                               toVersion: "2.1", source: .github, outcome: .failed(message: "Checksum mismatch")),
            UpdateHistoryEntry(bundleID: "com.example.a", appName: "Alpha", fromVersion: "1.1",
                               toVersion: "1.0", source: nil, date: .now.addingTimeInterval(-86_400),
                               outcome: .rolledBack),
        ],
        onClear: {}
    )
    .frame(width: 980, height: 700)
}
