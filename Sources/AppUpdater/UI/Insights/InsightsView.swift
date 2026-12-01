import AppKit
import AppUpdaterCore
import SwiftUI

/// Insights page (docs/ideas/ui-redesign/pages/insights.html): a headline, the library at a glance,
/// warnings grouped by kind with an inspector explaining cause → effect → fix, then where the space
/// goes. Also the analyzing and first-run states. Stateless about data: the caller owns loading.
struct InsightsView: View {
    let report: InsightsReport?
    let isLoading: Bool
    /// Apps being analyzed, for "Analyzing 48 apps"; optional because the report may not exist yet.
    var appCount: Int?
    /// Per-measurement progress while analyzing; nil shows an indeterminate bar.
    var progress: InsightsProgress?
    let onSelectApp: (InstalledApp) -> Void
    let onRefresh: () -> Void

    @State private var state = InsightsPageState()
    @AppStorage(WarningDismissals.defaultsKey) private var dismissals = WarningDismissals()
    @FocusState private var isListFocused: Bool

    private static let inspectorWidth: CGFloat = 276

    private var phase: InsightsPhase {
        if isLoading { return .loading }
        return report == nil ? .firstRun : .report
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                InsightsLoadingView(appCount: progress?.total ?? appCount ?? report?.totalApps, progress: progress)
            case .firstRun:
                InsightsFirstRunView(onAnalyze: onRefresh)
            case .report:
                if let report { reportView(report) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Palette.canvas)
        .windowToolbar { InsightsToolbar(state: state, onRefresh: onRefresh) }
        .onAppear(perform: syncToolbar)
        .onChange(of: isLoading) { syncToolbar() }
        .onChange(of: report?.generatedAt) { syncToolbar() }
        .onChange(of: appCount) { syncToolbar() }
    }

    private func syncToolbar() {
        state.phase = phase
        state.generatedAt = report?.generatedAt
        state.appCount = appCount ?? report?.totalApps
    }

    // MARK: Report

    private func reportView(_ fullReport: InsightsReport) -> some View {
        let content = InsightsPageContent(fullReport: fullReport, dismissals: dismissals, state: state)
        let selected = resolvedSelection(content)
        let showsInspector = state.showsInspector && !content.isClear
        return HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    InsightsReportPage(
                        content: content, state: state, selection: selected?.id,
                        actions: rowActions(content), onJump: { anchor in
                            withAnimation(Theme.Motion.content) { proxy.scrollTo(anchor, anchor: .top) }
                        }
                    )
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .focusable()
                .focused($isListFocused)
                .focusEffectDisabled()
                .onKeyPress(keys: [.upArrow, .downArrow, .delete, .return]) { press in
                    handle(press, content: content, proxy: proxy)
                }
            }
            if showsInspector {
                WarningInspector(
                    entry: selected,
                    insight: selected.flatMap(content.insight(for:)),
                    isDismissed: selected.map(content.isDismissed) ?? false,
                    actions: rowActions(content)
                )
                .frame(width: Self.inspectorWidth)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: showsInspector)
    }

    /// The stored selection while it is still listed, otherwise the most urgent warning.
    private func resolvedSelection(_ content: InsightsPageContent) -> AppWarningEntry? {
        content.entry(state.selection) ?? content.defaultSelection
    }

    private func rowActions(_ content: InsightsPageContent) -> WarningRowActions {
        WarningRowActions(
            select: { entry in
                state.selection = entry.id
                isListFocused = true
            },
            selectApp: onSelectApp,
            dismiss: { dismiss($0, content: content) },
            restore: { update(dismissals.restoring($0)) },
            hideCategory: { update(dismissals.hiding($0)) },
            showCategory: { update(dismissals.showing($0)) },
            restoreAll: { update(WarningDismissals()) },
            toggleCollapsed: { group in
                let collapsed = content.isCollapsed(group)
                withAnimation(Theme.Motion.content) {
                    state.collapseOverrides = state.collapseOverrides.merging([group.category: !collapsed]) { _, new in new }
                }
            }
        )
    }

    /// Dismisses a warning and, when it was selected, moves the selection to the next row.
    private func dismiss(_ entry: AppWarningEntry, content: InsightsPageContent) {
        if resolvedSelection(content)?.id == entry.id {
            let rows = content.navigableEntries.filter { !content.isDismissed($0) }
            let index = rows.firstIndex { $0.id == entry.id }
            let next = index.flatMap { rows.indices.contains($0 + 1) ? rows[$0 + 1] : ($0 > 0 ? rows[$0 - 1] : nil) }
            state.selection = next?.id
        }
        update(dismissals.dismissing(entry))
    }

    private func update(_ newValue: WarningDismissals) {
        withAnimation(Theme.Motion.content) { dismissals = newValue }
    }

    // MARK: Keyboard

    /// ↑ ↓ move, ⌫ dismiss, ⌘⌫ hide the kind, ⌘↩ show the app. Only while the list has focus.
    private func handle(_ press: KeyPress, content: InsightsPageContent, proxy: ScrollViewProxy) -> KeyPress.Result {
        guard let current = resolvedSelection(content) else { return .ignored }
        let isCommand = press.modifiers.contains(.command)
        switch press.key {
        case .delete:
            if isCommand {
                update(dismissals.hiding(current.warning.kind.category))
            } else if !content.isDismissed(current) {
                dismiss(current, content: content)
            }
            return .handled
        case .return:
            guard isCommand else { return .ignored }
            onSelectApp(current.app)
            return .handled
        default:
            return move(by: press.key == .downArrow ? 1 : -1, from: current, content: content, proxy: proxy)
        }
    }

    private func move(
        by step: Int, from current: AppWarningEntry, content: InsightsPageContent, proxy: ScrollViewProxy
    ) -> KeyPress.Result {
        let rows = content.navigableEntries
        guard !rows.isEmpty else { return .ignored }
        let index = rows.firstIndex { $0.id == current.id } ?? 0
        let next = rows[min(max(index + step, 0), rows.count - 1)]
        state.selection = next.id
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next.id, anchor: .center) }
        return .handled
    }
}

extension InsightsReport {
    /// The same report limited to apps matching `query` (name, bundle id, warning titles);
    /// library totals are kept so the headline still describes the whole library.
    func filtered(by query: SearchQuery) -> InsightsReport {
        guard !query.isEmpty else { return self }
        let matches: (AppInsight) -> Bool = { insight in
            query.matches(fields: [insight.app.name, insight.app.bundleIdentifier] + insight.warnings.map(\.title))
        }
        let groups = warningGroups.compactMap { group -> WarningGroup? in
            let entries = group.entries.filter {
                query.matches($0.app.name, $0.app.bundleIdentifier, $0.warning.title)
            }
            return entries.isEmpty ? nil : WarningGroup(severity: group.severity, entries: entries)
        }
        return InsightsReport(
            generatedAt: generatedAt,
            apps: apps.filter(matches),
            totalApps: totalApps,
            totalSizeInBytes: totalSizeInBytes,
            largestApps: largestApps.filter(matches),
            unusedApps: unusedApps.filter(matches),
            intelOnlyApps: intelOnlyApps.filter(matches),
            warningGroups: groups
        )
    }
}
