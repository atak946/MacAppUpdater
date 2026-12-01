import AppKit
import MaintenanceCore
import SwiftUI

/// Demo `.list-col`: the `.thead` with select-all over the children of the folder on screen, and
/// the floating selection bar. ⌘⌫ moves the checked rows to the Trash while the list has focus
/// (never while typing in the search field).
struct DiskUsageTable: View {
    let model: DiskUsageModel
    let folder: DiskUsageNode
    /// The folder's children after search and filter.
    let children: [DiskUsageNode]
    let isFiltering: Bool
    @Binding var hoveredID: String?

    @FocusState private var isListFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            columnHeader
            if children.isEmpty {
                EmptyStateView(
                    symbol: "line.3.horizontal.decrease.circle",
                    title: String(localized: "Nothing to show"),
                    message: isFiltering
                        ? String(localized: "Try another search term.")
                        : String(localized: "This folder is empty or could not be read.")
                )
                .frame(maxHeight: .infinity)
            } else {
                rows
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) {
            // Hidden while the Trash sheet is up, so esc and ⌘R belong to the sheet.
            if !model.selection.isEmpty, model.trashJob == nil {
                DiskUsageSelectionBar(
                    selected: model.selectedNodes,
                    isTrashing: model.isTrashing,
                    onReveal: model.revealSelection,
                    onTrash: model.prepareTrashForSelection,
                    onClear: model.clearSelection
                )
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: model.selection.isEmpty)
    }

    /// `.thead`: 34 pt, 11.5 pt medium secondary labels; Size is the sorted column.
    private var columnHeader: some View {
        HStack(spacing: DiskUsageStyle.columnGap) {
            CleanupCheckbox(state: model.selectionState(of: children)) { model.toggleAll(children) }
                .help(model.selectionState(of: children) == .all
                      ? String(localized: "Deselect All") : String(localized: "Select All"))
                .disabled(children.isEmpty)
            Color.clear.frame(width: DiskUsageStyle.icon, height: 1)
            Text("Name").frame(maxWidth: .infinity, alignment: .leading)
            Text("Share").frame(width: DiskUsageStyle.shareWidth, alignment: .leading)
            HStack(spacing: 3) {
                Text("Size")
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(Theme.Palette.textPrimary)
            .frame(width: DiskUsageStyle.sizeWidth, alignment: .trailing)
            .help(String(localized: "Sorted by size, largest first"))
            Text("Files").frame(width: DiskUsageStyle.filesWidth, alignment: .trailing)
            Color.clear.frame(width: DiskUsageStyle.actionsWidth, height: 1)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(Theme.Palette.textSecondary)
        .padding(.leading, DiskUsageStyle.rowLeading)
        .padding(.trailing, DiskUsageStyle.rowTrailing)
        .frame(height: DiskUsageStyle.headerHeight)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var rows: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(children) { node in row(node) }
            }
            // Room for the floating selection bar over the last row.
            .padding(.bottom, model.selection.isEmpty ? 0 : 64)
        }
        .focusable()
        .focused($isListFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.delete]) { press in
            guard press.modifiers.contains(.command), !model.selection.isEmpty else { return .ignored }
            model.prepareTrashForSelection()
            return .handled
        }
    }

    private func row(_ node: DiskUsageNode) -> some View {
        DiskUsageRow(
            node: node,
            share: Double(node.sizeInBytes) / Double(max(folder.sizeInBytes, 1)),
            isRescanning: model.isRescanning(node),
            isSelected: model.isSelected(node),
            isHighlighted: hoveredID == node.id,
            onToggle: { model.toggleSelection(node); isListFocused = true },
            onOpen: { activate(node) },
            onReveal: { model.reveal(node) },
            onTrash: { trashFromRow(node) },
            onHover: { inside in
                if inside {
                    if hoveredID != node.id { hoveredID = node.id }
                } else if hoveredID == node.id {
                    hoveredID = nil
                }
            }
        )
        .contextMenu { menu(for: node) }
    }

    @ViewBuilder
    private func menu(for node: DiskUsageNode) -> some View {
        if node.kind != .smallFiles {
            if DiskUsageStyle.canOpen(node) {
                Button("Open", systemImage: "arrow.right.circle") { model.open(node) }
            }
            if node.isFolder {
                Button("Rescan This Folder", systemImage: "arrow.clockwise") {
                    Task { await model.rescan(node) }
                }
                .disabled(model.isRescanning(node))
            }
            Button("Reveal in Finder", systemImage: "folder") { model.reveal(node) }
            Button("Copy Path", systemImage: "doc.on.doc") { model.copyPath(node) }
            Divider()
            if model.isSelected(node), model.selection.count > 1 {
                let batch = model.selectedNodes
                Button("Move \(batch.count) Selected Items to Trash…", systemImage: "trash", role: .destructive) {
                    model.prepareTrash(batch)
                }
            } else {
                Button("Move to Trash…", systemImage: "trash", role: .destructive) { model.prepareTrash([node]) }
            }
        } else {
            Button("Reveal Folder in Finder", systemImage: "folder") { model.openInFinder(node) }
        }
    }

    /// ⌘-click checks a row; a plain click opens a folder, or checks a file (files cannot be opened).
    private func activate(_ node: DiskUsageNode) {
        isListFocused = true
        let wantsSelection = NSEvent.modifierFlags.contains(.command)
        if wantsSelection || !DiskUsageStyle.canOpen(node) {
            model.toggleSelection(node)
        } else {
            model.open(node)
        }
    }

    /// A checked row's Trash button takes the whole batch; any other row goes alone.
    private func trashFromRow(_ node: DiskUsageNode) {
        model.prepareTrash(model.isSelected(node) ? model.selectedNodes : [node])
    }
}
