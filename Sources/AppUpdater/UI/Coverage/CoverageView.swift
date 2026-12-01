import AppKit
import AppUpdaterCore
import SwiftUI

/// Per-app actions offered for untracked apps. The caller owns persistence and navigation.
struct CoverageActions {
    var mapGitHubRepo: (InstalledApp) -> Void
    var searchHomebrew: (InstalledApp) -> Void
    var reportMissing: (InstalledApp) -> Void
    var ignore: (InstalledApp) -> Void
    var selectApp: (InstalledApp) -> Void
}

/// Coverage page (docs/ideas/ui-redesign/pages/coverage.html): which update source keeps each app
/// current, what is missed and why, with an inspector for the selected app. Its "Excluded" tab
/// lists the rules that keep updates out of the way.
struct CoverageView: View {
    let viewModel: UpdatesViewModel
    let actions: CoverageActions

    @State private var page: CoveragePageState
    @FocusState private var isListFocused: Bool
    @Environment(\.coverageDemoData) private var demoData

    private static let inspectorWidth: CGFloat = 276
    static let filterAnchor = "coverage.filter"

    init(viewModel: UpdatesViewModel, actions: CoverageActions, initialTab: CoverageTab = .coverage) {
        self.viewModel = viewModel
        self.actions = actions
        _page = State(initialValue: CoveragePageState(tab: initialTab))
    }

    private var data: CoverageData { demoData ?? .live(viewModel) }

    var body: some View {
        let data = self.data
        let sections = data.report.map { CoverageSections(report: $0, filter: page.filter, query: SearchQuery(page.search)) }
        let selection = resolvedSelection(sections)
        HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    content(data: data, sections: sections, selection: selection, proxy: proxy)
                        .padding(.bottom, 40)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .overlay(alignment: .bottom) { toastOverlay }
                .focusable()
                .focused($isListFocused)
                .focusEffectDisabled()
                .onKeyPress(.downArrow) { move(by: 1, sections: sections, from: selection, proxy: proxy) }
                .onKeyPress(.upArrow) { move(by: -1, sections: sections, from: selection, proxy: proxy) }
                .onKeyPress(keys: [.return, .delete, "g"], phases: .down) { press in
                    handleKey(press, selection: selection, report: data.report)
                }
                .onCopyCommand { copyItems(selection: selection, report: data.report) }
            }
            if page.tab == .coverage, page.showsInspector, let report = data.report, let selection {
                CoverageInspector(report: report, data: data, selection: selection, actions: inspectorActions)
                    .frame(width: Self.inspectorWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(Theme.Palette.canvas)
        .windowToolbar { CoverageToolbar(page: page, viewModel: viewModel, onRefresh: { refresh() }) }
    }

    // MARK: Content

    @ViewBuilder
    private func content(
        data: CoverageData, sections: CoverageSections?, selection: CoverageSelection?, proxy: ScrollViewProxy
    ) -> some View {
        switch page.tab {
        case .excluded:
            CoverageExcludedTab(rules: data.rules, search: page.search, icon: data.iconLookup) { rule in
                remove(rule)
            }
        case .coverage:
            if let report = data.report, report.totalApps > 0, let sections {
                CoverageReportContent(
                    report: report, sections: sections, data: data, page: page, selection: selection,
                    actions: pageActions, onSelect: { select($0) }, onRefresh: { refresh() }, proxy: proxy
                )
            } else if data.isLoading {
                CoverageLoadingContent(appCount: data.appCount, progress: data.progress)
            } else {
                CoverageNoDataContent(onRefresh: { refresh() })
            }
        }
    }

    // MARK: Selection

    /// The stored selection while it is still listed, otherwise the first app that needs attention.
    private func resolvedSelection(_ sections: CoverageSections?) -> CoverageSelection? {
        guard let sections else { return nil }
        let order = selectables(sections)
        if let selection = page.selection, order.contains(selection) { return selection }
        if let app = sections.untracked.first { return .untracked(app.bundleIdentifier) }
        return sections.failed.first.map { .failed($0.id) }
    }

    private func selectables(_ sections: CoverageSections) -> [CoverageSelection] {
        sections.untracked.map { .untracked($0.bundleIdentifier) }
            + sections.failed.map { .failed($0.id) }
            + sections.trackedBySize.flatMap { source in
                CoverageTrackedSection.shownApps(source, expanded: page.expandedSources)
                    .map { CoverageSelection.tracked(source.source, $0.bundleIdentifier) }
            }
    }

    private func select(_ item: CoverageSelection) {
        page.selection = item
        isListFocused = true
    }

    private func move(
        by step: Int, sections: CoverageSections?, from current: CoverageSelection?, proxy: ScrollViewProxy
    ) -> KeyPress.Result {
        guard page.tab == .coverage, let sections else { return .ignored }
        let order = selectables(sections)
        guard !order.isEmpty else { return .ignored }
        let index = current.flatMap(order.firstIndex(of:)) ?? -1
        let next = order[min(max(index + step, 0), order.count - 1)]
        page.selection = next
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next, anchor: .center) }
        return .handled
    }

    // MARK: Keyboard

    /// ⌘G maps, ⌘⌫ ignores and ↩ shows the app, only while the list has focus (never in a text field).
    private func handleKey(_ press: KeyPress, selection: CoverageSelection?, report: CoverageReport?) -> KeyPress.Result {
        guard page.tab == .coverage, let selection, let app = app(for: selection, in: report) else { return .ignored }
        switch press.key {
        case "g" where press.modifiers == .command:
            actions.mapGitHubRepo(app)
        case .delete where press.modifiers == .command:
            guard case .tracked = selection else {
                pageActions.ignore(app)
                return .handled
            }
            return .ignored
        case .return where press.modifiers.isEmpty:
            actions.selectApp(app)
        default:
            return .ignored
        }
        return .handled
    }

    private func copyItems(selection: CoverageSelection?, report: CoverageReport?) -> [NSItemProvider] {
        guard case .failed(let id)? = selection, let check = report?.failed.first(where: { $0.id == id }) else { return [] }
        return [NSItemProvider(object: CoverageFailedInspector.errorText(check) as NSString)]
    }

    private func app(for selection: CoverageSelection, in report: CoverageReport?) -> InstalledApp? {
        guard let report else { return nil }
        switch selection {
        case .untracked(let id): return report.untracked.first { $0.bundleIdentifier == id }
        case .failed(let id): return report.failed.first { $0.id == id }?.app
        case .tracked(let kind, let id):
            return report.bySource.first { $0.source == kind }?.apps.first { $0.bundleIdentifier == id }
        }
    }

    // MARK: Actions

    private var inspectorActions: CoverageInspectorActions {
        CoverageInspectorActions(
            coverage: pageActions,
            recheck: { refresh() },
            install: { update in Task { await viewModel.install(update) } }
        )
    }

    private func refresh() {
        Task { await viewModel.refresh() }
    }

    private func remove(_ rule: ExcludedRule) {
        guard !rule.isManaged else { return }
        let previous = viewModel.exclusions
        let name = rule.name ?? rule.bundleID
        withAnimation(Theme.Motion.content) {
            switch rule.kind {
            case .ceiling: viewModel.removeCeiling(rule.bundleID)
            case .ignored, .skipped: viewModel.include(rule.bundleID)
            }
        }
        let message = rule.kind == .ceiling
            ? String(localized: "\(name) can update to new major versions again")
            : String(localized: "\(name) updates will be offered again")
        showToast(message, undo: previous)
    }

    /// The caller's actions, with an undo toast after Ignore (demo `toast(…, onUndo)`).
    private var pageActions: CoverageActions {
        var wrapped = actions
        wrapped.ignore = { app in
            let previous = viewModel.exclusions
            withAnimation(Theme.Motion.content) { actions.ignore(app) }
            showToast(String(localized: "\(app.name) is ignored · moved to Excluded"), undo: previous)
        }
        return wrapped
    }

    private func showToast(_ message: String, undo previous: ExclusionRules?) {
        let changed = previous.map { $0 != viewModel.exclusions } ?? false
        withAnimation(Theme.Motion.hover) {
            page.toast = CoverageToastMessage(message: message, previousRules: changed ? previous : nil)
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toast = page.toast {
            CoverageToast(toast: toast) { rules in
                withAnimation(Theme.Motion.content) { viewModel.restoreExclusions(rules) }
                dismissToast(toast)
            } onDismiss: {
                dismissToast(toast)
            }
            .id(toast.id)
            .transition(.opacity.combined(with: .offset(y: 8)))
        }
    }

    private func dismissToast(_ toast: CoverageToastMessage) {
        guard page.toast?.id == toast.id else { return }
        withAnimation(Theme.Motion.hover) { page.toast = nil }
    }
}
