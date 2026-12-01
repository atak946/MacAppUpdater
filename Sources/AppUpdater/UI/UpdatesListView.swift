import AppUpdaterCore
import SwiftUI

/// Updates page (docs/ideas/ui-redesign/3-premium-mac.html `#page-updates`): page head, security
/// callout, "Ready to install" / "Needs you" / "Command Line Tools" sections, the 276 pt inspector
/// and a floating selection bar.
struct UpdatesListView: View {
    let viewModel: UpdatesViewModel
    let updates: [AvailableUpdate]
    /// Homebrew formulae shown as their own section; nil on per-source pages.
    var formulaeModel: FormulaeModel?

    @State private var searchText = ""
    /// Checked updates for "Update Selected".
    @State private var selection: Set<AvailableUpdate.ID> = []
    @State private var isInstallingSelection = false
    /// Row shown in the right-hand inspector; nil follows the first row.
    @State private var focusedID: AvailableUpdate.ID?
    /// Row whose release-notes preview is open (hover, or space on the focused row).
    @State private var previewID: AvailableUpdate.ID?
    @AppStorage("updates.showsInspector") private var showsInspector = true
    @FocusState private var isListFocused: Bool
    /// Ids this page shows, kept live for the toolbar's Update All / Update Selected.
    @State private var pageIDs: Set<AvailableUpdate.ID> = []

    var body: some View {
        let ordered = Self.securityFirst(updates)
        let visible = SearchQuery(searchText).filter(ordered) { update in
            [update.app.name, update.app.bundleIdentifier, update.app.shortVersion, update.newVersion,
             update.source.displayName]
        }
        Group {
            if ordered.isEmpty && !hasFormulae {
                emptyState
            } else {
                HStack(spacing: 0) {
                    listColumn(ordered: ordered, visible: visible)
                    if showsInspector, let focused = inspectorUpdate(visible) {
                        UpdatesInspector(update: focused, viewModel: viewModel, ownsUpdateShortcut: selectionCount == 0)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .animation(Theme.Motion.content, value: showsInspector)
            }
        }
        .background(Theme.Palette.canvas)
        .windowToolbar { toolbarItems }
        .onAppear(perform: appeared)
        .onChange(of: updates.map(\.id)) { _, ids in pageIDs = Set(ids) }
        .task {
            if let formulaeModel, formulaeModel.state == .idle { await formulaeModel.refresh() }
        }
        .onChange(of: selectableIDs) { _, ids in
            let kept = selection.intersection(ids)
            if kept != selection { selection = kept }
        }
    }

    // MARK: List

    private func listColumn(ordered: [AvailableUpdate], visible: [AvailableUpdate]) -> some View {
        ZStack(alignment: .bottom) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        DemoPageHead(title: String(localized: "Updates"), summary: summary(ordered))
                        if ordered.isEmpty {
                            emptyState.frame(minHeight: 160)
                        } else if visible.isEmpty {
                            EmptyStateView(
                                symbol: "magnifyingglass",
                                title: String(localized: "No updates match"),
                                message: String(localized: "Try another search term.")
                            )
                            .frame(minHeight: 200)
                        } else {
                            UpdatesGroupedList(
                                viewModel: viewModel, updates: visible, selection: $selection, previewID: $previewID,
                                focusedID: showsInspector ? inspectorUpdate(visible)?.id : nil,
                                onFocus: { focusedID = $0.id; showsInspector = true; isListFocused = true }
                            )
                            // Its release-notes preview may hang over the sections below.
                            .zIndex(1)
                        }
                        if let formulaeModel, hasFormulae {
                            UpdatesFormulaeSection(model: formulaeModel)
                                .padding(.top, 18)
                                .padding(.horizontal, 20)
                        }
                        // Demo spacer under the last section, room for the selection bar.
                        Color.clear.frame(height: 84)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .focusable()
                .focused($isListFocused)
                .focusEffectDisabled()
                .onKeyPress(.downArrow) { moveFocus(by: 1, in: visible, proxy: proxy) }
                .onKeyPress(.upArrow) { moveFocus(by: -1, in: visible, proxy: proxy) }
                .onKeyPress(.space) { toggleNotes(visible) }
            }
            if selectionCount > 0 {
                UpdatesSelectionBar(
                    count: selectionCount,
                    size: viewModel.totalDownloadSize(updates.filter { selection.contains($0.id) }),
                    isBusy: isInstallingSelection,
                    canSkip: !selection.isEmpty,
                    onUpdate: installSelection,
                    onSkip: skipSelection,
                    onClear: clearSelection
                )
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: selectionCount == 0)
        .frame(maxWidth: .infinity)
    }

    /// Demo `[data-summary]`: "**14 updates**, one fixes a security issue. 2 need you before they can
    /// install · 2.6 GB in total." with the security clause in red.
    /// "one fixes an exploited vulnerability" when CISA lists one of its CVEs as exploited in the wild.
    private func securityClause(security: Int, exploited: Int) -> String {
        if exploited == 1 { return String(localized: "one fixes an exploited vulnerability") }
        if exploited > 1 { return String(localized: "\(exploited) fix exploited vulnerabilities") }
        return security == 1
            ? String(localized: "one fixes a security issue")
            : String(localized: "\(security) fix security issues")
    }

    private func summary(_ ordered: [AvailableUpdate]) -> Text {
        let pending = ordered.filter { viewModel.installState(for: $0) != .installed }
        let count = pending.count + (formulaeModel?.upgradable.count ?? 0)
        let security = pending.filter { $0.securityInfo != nil }.count
        let needs = UpdatesGroupedList.members(of: .needsYou, in: pending, excluding: [], viewModel: viewModel)
            .filter { $0.securityInfo == nil }.count
        var text = Text(count == 1 ? String(localized: "1 update") : String(localized: "\(count) updates"))
            .fontWeight(.medium)
            .foregroundStyle(Theme.Palette.textPrimary)
        let exploited = pending.filter(viewModel.isActivelyExploited).count
        if security > 0 {
            text = text + Text(verbatim: ", ") + Text(securityClause(security: security, exploited: exploited))
                .fontWeight(.medium)
                .foregroundStyle(Theme.Palette.danger)
        }
        var tail = needs == 0
            ? String(localized: "All of them install on their own")
            : (needs == 1
                ? String(localized: "1 needs you before it can install")
                : String(localized: "\(needs) need you before they can install"))
        if let size = viewModel.totalDownloadSize(pending) {
            tail += " · " + String(localized: "\(size) in total")
        }
        return text + Text(verbatim: ". \(tail).")
    }

    // MARK: Focus and keys

    /// The focused update, or the first one on screen so the panel is never empty.
    private func inspectorUpdate(_ visible: [AvailableUpdate]) -> AvailableUpdate? {
        let order = UpdatesGroupedList.displayOrder(visible, viewModel: viewModel)
        return order.first { $0.id == focusedID } ?? order.first
    }

    private func moveFocus(by step: Int, in visible: [AvailableUpdate], proxy: ScrollViewProxy) -> KeyPress.Result {
        let order = UpdatesGroupedList.displayOrder(visible, viewModel: viewModel)
        guard !order.isEmpty else { return .ignored }
        let current = order.firstIndex { $0.id == (inspectorUpdate(visible)?.id) } ?? 0
        let next = order[min(max(current + step, 0), order.count - 1)]
        focusedID = next.id
        if previewID != nil { previewID = nil }
        showsInspector = true
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next.id, anchor: .center) }
        return .handled
    }

    /// Space: the release-notes preview of the focused row (demo "space notes" / "Quick Look").
    private func toggleNotes(_ visible: [AvailableUpdate]) -> KeyPress.Result {
        guard let focused = inspectorUpdate(visible) else { return .ignored }
        previewID = previewID == focused.id ? nil : focused.id
        return .handled
    }

    // MARK: Selection

    /// Checked apps plus checked command-line tools.
    private var selectionCount: Int { selection.count + (formulaeModel?.selectedFormulae.count ?? 0) }

    private func clearSelection() {
        selection = []
        formulaeModel?.clearSelection()
    }

    private func skipSelection() {
        updates.filter { selection.contains($0.id) }.forEach(viewModel.skipVersion(of:))
        selection = []
    }

    /// Sequential, like Update All, to avoid competing disk images; formulae follow the apps.
    private func installSelection() {
        let queue = updates.filter { selection.contains($0.id) }
        isInstallingSelection = true
        Task {
            for update in queue {
                await viewModel.install(update)
                selection.remove(update.id)
            }
            await formulaeModel?.upgradeSelected()
            isInstallingSelection = false
        }
    }

    private var hasFormulae: Bool { !(formulaeModel?.formulae.isEmpty ?? true) }

    /// Updates that can still be checked: not installed and not mid-install.
    private var selectableIDs: Set<AvailableUpdate.ID> {
        Set(updates.filter { Self.isSelectable(viewModel.installState(for: $0)) }.map(\.id))
    }

    static func isSelectable(_ state: UpdatesViewModel.InstallState) -> Bool {
        state != .installed && !state.isBusy
    }

    /// Security updates float to the top; the stable partition keeps the incoming order otherwise.
    static func securityFirst(_ updates: [AvailableUpdate]) -> [AvailableUpdate] {
        updates.filter { $0.securityInfo != nil } + updates.filter { $0.securityInfo == nil }
    }

    private func appeared() {
        pageIDs = Set(updates.map(\.id))
        // Screenshot staging only; empty in the real app.
        if selection.isEmpty, !UpdatesScreenshotState.selection.isEmpty {
            selection = UpdatesScreenshotState.selection.intersection(selectableIDs)
        }
        if previewID == nil, let staged = UpdatesScreenshotState.previewID { previewID = staged }
    }

    // MARK: Toolbar

    @ViewBuilder
    private var toolbarItems: some View {
        GlassSearchField(prompt: String(localized: "Search updates"), text: $searchText)
        Button { Task { await viewModel.refresh() } } label: { Image(systemName: "arrow.clockwise") }
            .buttonStyle(IconButtonStyle())
            .disabled(viewModel.isBusy)
            .help("Check for updates (⌘R)")
        UpdatesInstallButton(
            viewModel: viewModel, formulaeModel: formulaeModel, pageIDs: $pageIDs, selection: $selection
        )
        Button { showsInspector.toggle() } label: { Image(systemName: "sidebar.right") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("i", modifiers: [.option, .command])
            .help(showsInspector ? "Hide inspector (⌥⌘I)" : "Show inspector (⌥⌘I)")
            .padding(.leading, 4)
    }

    // MARK: Empty states

    @ViewBuilder
    private var emptyState: some View {
        switch viewModel.state {
        case .idle, .scanning, .checking:
            EmptyStateView(
                symbol: nil,
                title: String(localized: "Looking for updates…"),
                message: String(localized: "Checking every app against its update source.")
            )
        case .failed(let message):
            EmptyStateView(
                symbol: "exclamationmark.triangle.fill",
                tint: Theme.Palette.warning,
                title: String(localized: "Couldn't check for updates"),
                message: message,
                actionTitle: String(localized: "Try Again"),
                action: { Task { await viewModel.refresh() } }
            )
        case .loaded:
            EmptyStateView(
                symbol: "checkmark.seal.fill",
                tint: Theme.Palette.success,
                title: String(localized: "Everything is up to date"),
                message: String(localized: "\(viewModel.installedApps.count) apps checked. Nice and tidy.")
            )
        }
    }
}

/// Screenshot staging for the Updates page (checked rows, open release-notes preview). The demo
/// stage sets it before rendering; the real app never touches it.
@MainActor
enum UpdatesScreenshotState {
    static var selection: Set<AvailableUpdate.ID> = []
    static var previewID: AvailableUpdate.ID?
}
