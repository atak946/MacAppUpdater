import AppKit
import MaintenanceCore
import SwiftUI

/// Startup Items (docs/ideas/ui-redesign/pages/startup.html): the unsigned job as the one focal point,
/// a calm table with kind, signer and an enable switch, login items, and an inspector for the selection.
struct StartupItemsView: View {
    let model: StartupModel

    @State private var searchText = ""
    @State private var selectedID: StartupItem.ID?
    @State private var showsInspector = true
    @State private var removalCandidate: StartupItem?
    @AppStorage("startup.filter") private var filter: StartupFilter = .all
    @AppStorage("startup.sort") private var sort: StartupSort = .name
    @FocusState private var isListFocused: Bool

    private static let inspectorWidth: CGFloat = 276

    var body: some View {
        let content = StartupPageContent(model: model, filter: filter, sort: sort, search: searchText)
        let selected = content.resolved(selectedID)
        HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    page(content, selected: selected)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .focusable()
                .focused($isListFocused)
                .focusEffectDisabled()
                .onKeyPress(.downArrow) { move(by: 1, in: content, from: selected, proxy: proxy) }
                .onKeyPress(.upArrow) { move(by: -1, in: content, from: selected, proxy: proxy) }
                .onKeyPress(.space) { toggle(selected) }
                .onCopyCommand { selected.map { [NSItemProvider(object: $0.label as NSString)] } ?? [] }
            }
            if showsInspector {
                StartupInspector(model: model, item: selected) { removalCandidate = $0 }
                    .frame(width: Self.inspectorWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: showsInspector)
        .animation(Theme.Motion.hover, value: model.actionError)
        .background(Theme.Palette.canvas)
        .windowToolbar { toolbarItems }
        .task { await model.loadIfNeeded() }
        .confirmationDialog(
            removalTitle, isPresented: isConfirmingRemoval, titleVisibility: .visible, presenting: removalCandidate
        ) { item in
            Button("Move to Trash", role: .destructive) { Task { await model.remove(item) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The job’s property list goes to the Trash, so launchd stops trying to start it at login.")
        }
    }

    // MARK: Page

    @ViewBuilder
    private func page(_ content: StartupPageContent, selected: StartupItem?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StartupHead(model: model)
            if let failure = model.actionError {
                StartupErrorBanner(failure: failure) { model.actionError = nil }
                    .transition(.opacity)
            }
            if let unsigned = content.calloutItem {
                StartupUnsignedCallout(
                    item: unsigned,
                    onReview: { select(unsigned) },
                    onDisable: { Task { await model.setEnabled(false, for: unsigned) } }
                )
            }
            StartupFilterBar(model: model, content: content, filter: $filter, sort: $sort)
            StartupTable(
                model: model, content: content, selectedID: selected?.id,
                onSelect: select, onClear: clearSearchAndFilter
            )
            if !model.isReading {
                StartupLoginItemsSection(model: model)
            }
        }
        .padding(.bottom, 28)
    }

    private func select(_ item: StartupItem) {
        selectedID = item.id
        isListFocused = true
    }

    private func clearSearchAndFilter() {
        searchText = ""
        filter = .all
    }

    private var isConfirmingRemoval: Binding<Bool> {
        Binding(get: { removalCandidate != nil }, set: { if !$0 { removalCandidate = nil } })
    }

    private var removalTitle: String {
        guard let item = removalCandidate else { return "" }
        return String(localized: "Remove \(item.displayName)?")
    }

    // MARK: Keyboard
    // ↑↓ move, space switches the job on or off, and Copy (⌘C) copies its label while the list has focus.

    private func move(
        by step: Int, in content: StartupPageContent, from selected: StartupItem?, proxy: ScrollViewProxy
    ) -> KeyPress.Result {
        let ids = content.visible.map(\.id)
        guard !ids.isEmpty else { return .ignored }
        let current = selected.flatMap { ids.firstIndex(of: $0.id) } ?? 0
        let next = ids[min(max(current + step, 0), ids.count - 1)]
        selectedID = next
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next) }
        return .handled
    }

    private func toggle(_ item: StartupItem?) -> KeyPress.Result {
        guard let item, item.isControllable else { return .ignored }
        Task { await model.setEnabled(!item.isEnabled, for: item) }
        return .handled
    }

    // MARK: Toolbar

    @ViewBuilder
    private var toolbarItems: some View {
        GlassSearchField(prompt: String(localized: "Search startup items"), text: $searchText)
        Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("r", modifiers: .command)
            .help("Refresh (⌘R)")
        Button { showsInspector.toggle() } label: { Image(systemName: "sidebar.right") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("i", modifiers: [.option, .command])
            .help("Show or hide the inspector (⌥⌘I)")
            .padding(.leading, 4)
    }
}
