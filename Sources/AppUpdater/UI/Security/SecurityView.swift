import AppKit
import MaintenanceCore
import SwiftUI

/// Security & privacy screen (docs/ideas/ui-redesign/pages/security.html): a verdict with counts, the
/// protection that is off as a red callout, recommendations as a grouped list, passing checks folded
/// away, app permissions grouped by service, and an inspector explaining the selected item.
struct SecurityView: View {
    let model: SecurityModel

    @State private var selection: SecuritySelection?
    @State private var isAllGoodOpen = false
    @State private var filter: SecurityPermissionFilter = .all
    @State private var search = ""
    @State private var showsInspector = true
    @FocusState private var isListFocused: Bool

    private static let permissionsAnchor = "security.permissions"
    private static let inspectorWidth: CGFloat = 276

    private var content: SecurityPageContent {
        SecurityPageContent(model: model, isAllGoodOpen: isAllGoodOpen, filter: filter, search: search)
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    page(proxy: proxy)
                        .padding(.bottom, 28)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .focusable()
                .focused($isListFocused)
                .focusEffectDisabled()
                .onKeyPress(.downArrow) { move(by: 1, proxy: proxy) }
                .onKeyPress(.upArrow) { move(by: -1, proxy: proxy) }
                .onKeyPress(.return) { openSelectedSettings() }
            }
            if showsInspector {
                SecurityInspector(model: model, content: content, selection: resolvedSelection, actions: inspectorActions)
                    .frame(width: Self.inspectorWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: showsInspector)
        .background(Theme.Palette.canvas)
        .windowToolbar { toolbarItems }
        .onAppear(perform: model.runIfNeeded)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Back from System Settings: show the effect of the change right away.
            model.appDidBecomeActive()
            if model.needsFullDiskAccess { model.refreshPermissions() }
        }
    }

    // MARK: Page

    @ViewBuilder
    private func page(proxy: ScrollViewProxy) -> some View {
        if model.showsProgress || model.report == nil {
            SecurityCheckingList(model: model)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                SecurityHead(model: model, content: content)
                SecurityFindingsList(
                    model: model, content: content, selection: resolvedSelection,
                    isAllGoodOpen: $isAllGoodOpen, actions: listActions(proxy: proxy)
                )
                SecurityPermissionsSection(
                    model: model, content: content, filter: $filter, selection: resolvedSelection,
                    onSelect: { select(.app($0)) }
                )
                .id(Self.permissionsAnchor)
            }
        }
    }

    /// The stored selection while it is still on the page, otherwise the most urgent finding.
    private var resolvedSelection: SecuritySelection? {
        if let selection, content.selectables.contains(selection) { return selection }
        if case .finding(let id)? = selection, content.finding(id) != nil, !model.dismissedIDs.contains(id) {
            return selection
        }
        return content.defaultSelection
    }

    private func select(_ item: SecuritySelection) {
        selection = item
        isListFocused = true
    }

    private func listActions(proxy: ScrollViewProxy) -> SecurityListActions {
        SecurityListActions(
            select: select,
            hide: { finding in
                model.dismiss(finding)
                if resolvedSelection == .finding(finding.id) { selection = nil }
            },
            reviewPermissions: {
                filter = .flagged
                selection = .finding(SecurityFindingBuilder.leftoverPermissionsID)
                withAnimation(Theme.Motion.content) { proxy.scrollTo(Self.permissionsAnchor, anchor: .top) }
            }
        )
    }

    private var inspectorActions: SecurityListActions {
        SecurityListActions(
            select: select,
            hide: { finding in
                model.dismiss(finding)
                selection = nil
            },
            reviewPermissions: {
                filter = .flagged
                selection = .finding(SecurityFindingBuilder.leftoverPermissionsID)
            }
        )
    }

    // MARK: Keyboard

    private func move(by step: Int, proxy: ScrollViewProxy) -> KeyPress.Result {
        let items = content.selectables
        guard !items.isEmpty else { return .ignored }
        let current = resolvedSelection.flatMap(items.firstIndex(of:)) ?? 0
        let next = items[min(max(current + step, 0), items.count - 1)]
        selection = next
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next, anchor: .center) }
        return .handled
    }

    private func openSelectedSettings() -> KeyPress.Result {
        switch resolvedSelection {
        case .finding(let id)?:
            guard let url = content.finding(id)?.guidance.settingsURL else { return .ignored }
            model.openSettings(url)
        case .app(let client)?:
            model.openSettings(content.entries(forClient: client).first?.service.settingsURL)
        case nil:
            return .ignored
        }
        return .handled
    }

    // MARK: Toolbar

    @ViewBuilder
    private var toolbarItems: some View {
        GlassSearchField(prompt: String(localized: "Search apps"), text: $search)
        Button { model.runCheck() } label: {
            Label(
                model.isChecking ? String(localized: "Checking…") : String(localized: "Check Again"),
                systemImage: "arrow.clockwise"
            )
            .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.secondary)
        .disabled(model.isChecking)
        .keyboardShortcut("r", modifiers: .command)
        .help("Run all checks again (⌘R)")
        Button { showsInspector.toggle() } label: { Image(systemName: "sidebar.right") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("i", modifiers: [.option, .command])
            .help(showsInspector ? "Hide inspector (⌥⌘I)" : "Show inspector (⌥⌘I)")
            .padding(.leading, 4)
    }
}

/// Callbacks shared by the finding list and the inspector.
struct SecurityListActions {
    let select: (SecuritySelection) -> Void
    let hide: (SecurityFinding) -> Void
    let reviewPermissions: () -> Void
}
