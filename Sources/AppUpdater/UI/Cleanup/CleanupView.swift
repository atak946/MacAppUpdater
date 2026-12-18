import MaintenanceCore
import SwiftUI

/// Cleanup screen (docs/ideas/ui-redesign/pages/cleanup.html): start, scanning, review by safety with an
/// inspector, a confirmation sheet, cleaning progress and the result, empty and error states.
struct CleanupView: View {
    let model: CleanupModel

    @State private var search = ""
    @State private var isConfirming = false
    @State private var showsInspector = true
    @State private var focused: CleanupCategory?
    @State private var expanded: Set<CleanupCategory> = [.xcodeDerivedData, .removedAppLeftovers]
    @State private var showsAll: Set<CleanupCategory> = []
    @FocusState private var isListFocused: Bool
    @Environment(\.cleanupStartsConfirming) private var startsConfirming

    private static let inspectorWidth: CGFloat = 276

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.Palette.canvas)
            .overlay { if isConfirming { confirmation } }
            .windowToolbar { CleanupToolbar(model: model, search: $search, showsInspector: $showsInspector) }
            .onAppear(perform: loadSampleIfRequested)
            .onAppear { if startsConfirming { isConfirming = true } }
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle:
            CleanupStartView(model: model)
        case .scanning:
            CleanupScanningView(model: model)
        case .cleaning:
            CleanupCleaningView(model: model)
        case .ready(let report):
            if report.groups.isEmpty {
                CleanupEmptyView(onRescan: model.startScan)
            } else {
                review(report)
            }
        case .finished(let result):
            CleanupDoneView(
                result: result, icon: model.appIcon(for:), onRescan: model.startScan, onDone: model.dismissResult,
                onPutBack: model.startUndoLastClean
            )
        case .failed(let message):
            CleanupErrorView(message: message, onRetry: model.startScan)
        }
    }

    private func review(_ report: CleanupScanReport) -> some View {
        let page = CleanupPageContent(report: report, search: search)
        let focus = resolvedFocus(page)
        return HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    CleanupReviewList(
                        model: model, page: page, focused: focus, expanded: $expanded, showsAll: $showsAll,
                        onFocus: { category in
                            if focus == category { toggleExpanded(category) }
                            focused = category
                            isListFocused = true
                        },
                        onClean: { isConfirming = true }
                    )
                    .padding(.bottom, 28)
                }
                .focusable()
                .focused($isListFocused)
                .focusEffectDisabled()
                .onKeyPress(.downArrow) { move(by: 1, in: page, proxy: proxy) }
                .onKeyPress(.upArrow) { move(by: -1, in: page, proxy: proxy) }
                .onKeyPress(.rightArrow) { setExpanded(true, focus) }
                .onKeyPress(.leftArrow) { setExpanded(false, focus) }
                .onKeyPress(.space) {
                    guard let group = focus.flatMap(page.group(for:)) else { return .ignored }
                    model.toggleGroup(group)
                    return .handled
                }
            }
            if showsInspector, let group = focus.flatMap(page.group(for:)) {
                CleanupInspector(model: model, group: group)
                    .frame(width: Self.inspectorWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: showsInspector)
    }

    private var confirmation: some View {
        CleanupConfirmSheet(
            model: model,
            onCancel: { isConfirming = false },
            onConfirm: {
                isConfirming = false
                Task { await model.cleanSelected() }
            }
        )
    }

    // MARK: Focus and keyboard

    private func resolvedFocus(_ page: CleanupPageContent) -> CleanupCategory? {
        if let focused, page.group(for: focused) != nil { return focused }
        return page.orderedCategories.first
    }

    private func move(by step: Int, in page: CleanupPageContent, proxy: ScrollViewProxy) -> KeyPress.Result {
        let order = page.orderedCategories
        guard !order.isEmpty else { return .ignored }
        let current = resolvedFocus(page).flatMap(order.firstIndex(of:)) ?? 0
        let next = order[min(max(current + step, 0), order.count - 1)]
        focused = next
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next, anchor: .center) }
        return .handled
    }

    private func setExpanded(_ isOpen: Bool, _ category: CleanupCategory?) -> KeyPress.Result {
        guard let category else { return .ignored }
        withAnimation(Theme.Motion.content) {
            if isOpen { expanded.insert(category) } else { expanded.remove(category) }
        }
        return .handled
    }

    private func toggleExpanded(_ category: CleanupCategory) {
        withAnimation(Theme.Motion.content) {
            if expanded.contains(category) { expanded.remove(category) } else { expanded.insert(category) }
        }
    }

    // MARK: Debug

    private func loadSampleIfRequested() {
        #if DEBUG
        if CleanupSample.isRequested, model.state == .idle { model.loadSample() }
        #endif
    }
}

/// The report limited to the search, split into the two safety sections in demo order.
struct CleanupPageContent {
    let report: CleanupScanReport
    let search: String

    var groups: [CleanupGroup] {
        CleanupView.groups(of: report, matching: SearchQuery(search)).sorted { lhs, rhs in
            (CleanupCategory.displayOrder.firstIndex(of: lhs.category) ?? 99)
                < (CleanupCategory.displayOrder.firstIndex(of: rhs.category) ?? 99)
        }
    }

    func groups(in kind: CleanupSectionKind) -> [CleanupGroup] {
        groups.filter { kind.contains($0.category) }
    }

    var orderedCategories: [CleanupCategory] {
        CleanupSectionKind.allCases.flatMap { groups(in: $0).map(\.category) }
    }

    func group(for category: CleanupCategory) -> CleanupGroup? {
        report.groups.first { $0.category == category }
    }
}

extension CleanupView {
    /// The report's groups limited to a search: a matching category keeps its whole group, otherwise
    /// only the matching items stay. Report order is kept.
    nonisolated static func groups(of report: CleanupScanReport, matching query: SearchQuery) -> [CleanupGroup] {
        guard !query.isEmpty else { return report.groups }
        return report.groups.compactMap { group in
            if query.matches(group.category.title) { return group }
            let items = query.filter(group.items) { [$0.displayName, $0.url.path, $0.ownerBundleIdentifier] }
            return items.isEmpty ? nil : CleanupGroup(category: group.category, items: items)
        }
    }
}

private struct CleanupStartsConfirmingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Opens the confirmation sheet right away (screenshots of the "Confirm" state).
    var cleanupStartsConfirming: Bool {
        get { self[CleanupStartsConfirmingKey.self] }
        set { self[CleanupStartsConfirmingKey.self] = newValue }
    }
}
