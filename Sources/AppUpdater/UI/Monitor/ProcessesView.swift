import AppKit
import MonitorCore
import SwiftUI

/// Processes screen (docs/ideas/ui-redesign/pages/processes.html): apps grouped with their helpers,
/// one sorted column, hover actions on the row and an inspector that explains the selected app.
/// The window toolbar holds the search (name, bundle id, PID or :port), "Quit selected" and ⌥⌘I.
struct ProcessesView: View {
    let model: MonitorModel

    @AppStorage("processes.filter") private var filter: ProcessFilter = .apps
    @AppStorage("processes.chips") private var chipsRaw = ""
    @AppStorage("processes.sort") private var sortRaw = ProcessSortOrder.default.rawValue
    @AppStorage("processes.inspector") private var showsInspector = true
    @State private var pageSearch = ""
    @State private var dialog: ProcessDialog?
    /// The group of the last graceful quit, so a failure can name it and offer Force Quit….
    @State private var lastQuitTarget: ProcessGroup?

    private var chips: Set<ProcessChip> { ProcessChip.decode(chipsRaw) }
    private var sort: ProcessSortOrder { ProcessSortOrder(rawValue: sortRaw) }
    private var query: ProcessListQuery {
        ProcessListQuery(filter: filter, chips: chips, sort: sort, search: pageSearch)
    }

    var body: some View {
        HStack(spacing: 0) {
            ProcessListPane(model: model, query: query, filter: $filter, actions: listActions)
            if showsInspector {
                inspector.transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: showsInspector) // perf-guard: allow (inspector toggle, click-only)
        .background(Theme.Palette.canvas)
        .overlay { dialogOverlay }
        .background(escapeShortcut)
        .windowToolbar {
            ProcessToolbarItems(
                model: model, search: $pageSearch, showsInspector: $showsInspector,
                onQuitSelected: quitSelected
            )
        }
        .monitorObservation(model, demand: .ports)
        .onAppear { model.listQuery = query }
        .onChange(of: query) { _, newQuery in model.listQuery = newQuery }
        .onDisappear { model.isOrderFrozen = false }
    }

    // MARK: Inspector

    private var inspector: some View {
        let group = model.selection?.item.group
        return ProcessInspector(
            selection: model.selection,
            isLoading: !model.hasProcessSample,
            icon: group.flatMap { model.icon(for: $0) },
            canTerminate: (model.selection?.isRunning ?? false) && group.map { model.canTerminate($0) } == true,
            onClose: { model.select(nil) },
            onQuit: { if let group { quit(group) } },
            onForceQuit: { if let group { dialog = .forceQuit(group) } }
        )
    }

    // MARK: Actions

    private var listActions: ProcessListActions {
        ProcessListActions(
            select: { model.select($0) },
            toggleExpanded: { id in model.setExpanded(id, !model.expandedGroupIDs.contains(id)) },
            quit: quit,
            forceQuit: { dialog = .forceQuit($0) },
            quitMember: { process in Task { await model.terminate(process, mode: .graceful) } },
            forceQuitMember: { process in Task { await model.terminate(process, mode: .force) } },
            toggleChip: toggle,
            clearFilters: clearFilters,
            sort: { sortRaw = sort.toggled($0).rawValue }
        )
    }

    private func quit(_ group: ProcessGroup) {
        lastQuitTarget = group
        Task { await model.terminate(group, mode: .graceful) }
    }

    private func quitSelected() {
        guard let selection = model.selection, selection.isRunning else { return }
        quit(selection.item.group)
    }

    private func toggle(_ chip: ProcessChip) {
        var next = chips
        if next.contains(chip) { next.remove(chip) } else { next.insert(chip) }
        chipsRaw = ProcessChip.encode(next)
    }

    private func clearFilters() {
        filter = .all
        chipsRaw = ""
    }

    // MARK: Dialogs

    /// The confirmation in progress, else the last quit failure from the model.
    private var activeDialog: ProcessDialog? {
        if let dialog { return dialog }
        guard let message = model.errorMessage else { return nil }
        return .quitFailed(group: lastQuitTarget, message: message)
    }

    @ViewBuilder
    private var dialogOverlay: some View {
        if let active = activeDialog {
            let group = Self.group(of: active)
            ProcessDialogOverlay(
                dialog: active,
                icon: group.flatMap { model.icon(for: $0) },
                canForceQuit: group.map { model.canTerminate($0) } == true,
                onDismiss: dismissDialog,
                onForceQuit: { target in
                    dismissDialog()
                    Task { await model.terminate(target, mode: .force) }
                },
                onAskForceQuit: { target in
                    dismissDialog()
                    dialog = .forceQuit(target)
                }
            )
        }
    }

    private static func group(of dialog: ProcessDialog) -> ProcessGroup? {
        switch dialog {
        case .forceQuit(let group): group
        case .quitFailed(let group, _): group
        }
    }

    private func dismissDialog() {
        dialog = nil
        model.errorMessage = nil
        lastQuitTarget = nil
    }

    // MARK: Keyboard

    /// Esc closes the dialog, else the selection. Only installed while there is something to close,
    /// so it never shadows Esc in the search field or on other screens.
    @ViewBuilder
    private var escapeShortcut: some View {
        if activeDialog != nil || model.selection != nil {
            Button("Close details") {
                if activeDialog != nil { dismissDialog() } else { model.select(nil) }
            }
            .keyboardShortcut(.cancelAction)
            .hidden()
            .accessibilityHidden(true)
        }
    }
}
