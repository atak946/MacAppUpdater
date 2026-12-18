import MaintenanceCore
import SwiftUI

/// Disk Usage (docs/ideas/ui-redesign/3-premium-mac.html `#page-disk`): page head, then a 352 pt
/// sunburst column beside the size table of the folder on screen, with drill-down. Path, search,
/// rescan and Choose Folder… live in the window toolbar.
struct DiskUsageView: View {
    let model: DiskUsageModel

    /// Filters the folder on screen by name.
    @State private var searchText = ""
    @AppStorage("diskUsage.kindFilter") private var kindFilter: DiskUsageKindFilter = .all
    /// Shared by the sunburst and the table so hovering one lights up the other.
    @State private var hoveredID: String?

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Theme.Palette.canvas)
            .animation(Theme.Motion.hover, value: model.actionError)
            .overlay {
                if model.trashJob != nil {
                    DiskUsageTrashSheet(model: model).transition(.opacity)
                }
            }
            .animation(Theme.Motion.hover, value: model.trashJob == nil)
            .windowToolbar { DiskUsageToolbar(model: model, searchText: $searchText) }
            .onChange(of: visibleIDs) { _, ids in model.retainSelection(ids) }
            .onChange(of: model.current?.id) { _, _ in hoveredID = nil }
            .onExitCommand { model.clearSelection() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle:
            hero(.idle)
        case .scanning(let progress):
            hero(.scanning(progress))
        case .failed(let message):
            failed(message)
        case .loaded:
            if let current = model.current { loaded(current) }
        }
    }

    // MARK: Loaded

    private func loaded(_ current: DiskUsageNode) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            head(current)
            if let message = model.actionError {
                errorBanner(message)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
            grid(current)
        }
    }

    /// `.page-head` with the kind filter on its trailing edge.
    private func head(_ current: DiskUsageNode) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            DemoPageHead(
                title: String(localized: "Disk Usage"),
                summary: Text(DiskUsageSummary.text(for: current, isScanRoot: model.trail.count < 2))
            )
            .accessibilityElement(children: .combine)
            DemoSegmented(
                items: DiskUsageKindFilter.allCases.map { DemoSegmented<DiskUsageKindFilter>.Item(option: $0, title: $0.title) },
                selection: $kindFilter
            )
            .fixedSize()
            .padding(.trailing, 28)
            .padding(.bottom, 18)
        }
    }

    /// `.disk-grid`: hairline on top, chart column | hairline | list column.
    private func grid(_ current: DiskUsageNode) -> some View {
        HStack(spacing: 0) {
            DiskUsageSunburstPanel(
                folder: current,
                title: DiskUsageStyle.folderTitle(current, isScanRoot: model.trail.count < 2),
                hoveredID: $hoveredID, selection: model.selection, onOpen: open(_:),
                changes: model.changes, onShowChange: showChange(_:)
            )
            Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5)
            DiskUsageTable(
                model: model, folder: current, children: filtered(current.children),
                isFiltering: !searchText.isEmpty || kindFilter != .all, hoveredID: $hoveredID
            )
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    /// Opens a folder from the sunburst; an outer-ring click steps two levels down.
    private func open(_ path: [DiskUsageNode]) {
        for node in path { model.open(node) }
    }

    /// A "Changes" row: clears search and filter so the entry is visible, then shows it.
    private func showChange(_ path: String) {
        searchText = ""
        kindFilter = .all
        model.show(path: path)
    }

    // MARK: Other states

    private func hero(_ phase: DiskUsageScanHero.Phase) -> some View {
        DiskUsageScanHero(
            phase: phase,
            rootName: model.scanRoot.lastPathComponent,
            onScanHome: { model.scan(FileManager.default.homeDirectoryForCurrentUser) },
            onChooseFolder: model.chooseFolder,
            onCancel: model.cancelScan
        )
        .padding(EdgeInsets(top: 22, leading: 28, bottom: 28, trailing: 28))
    }

    private func failed(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(title: String(localized: "Disk Usage"), summary: Text("The last scan didn't finish."))
            EmptyStateView(
                symbol: "exclamationmark.triangle.fill", tint: Theme.Palette.danger,
                title: String(localized: "The scan failed"), message: message,
                actionTitle: String(localized: "Try Again"), action: { model.scan() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        }
    }

    /// Semantic callout: danger tint at low opacity with a hairline in the same hue.
    private func errorBanner(_ message: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        return HStack(spacing: Theme.Spacing.m) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.Palette.danger)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Dismiss") { model.actionError = nil }
                .buttonStyle(.secondary)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(shape.fill(Theme.Palette.dangerFill))
        .overlay(shape.strokeBorder(Theme.Palette.dangerLine, lineWidth: 0.5))
    }

    // MARK: Data

    private var visibleIDs: Set<String> {
        guard let current = model.current else { return [] }
        return Set(filtered(current.children).map(\.id))
    }

    private func filtered(_ nodes: [DiskUsageNode]) -> [DiskUsageNode] {
        let query = SearchQuery(searchText)
        let byKind = nodes.filter(kindFilter.includes)
        guard !query.isEmpty else { return byKind }
        return byKind.filter { $0.kind != .smallFiles && query.matches($0.name) }
    }
}

/// Folders only, files only, or both.
enum DiskUsageKindFilter: String, CaseIterable, Hashable {
    case all, folders, files

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .folders: String(localized: "Folders")
        case .files: String(localized: "Files")
        }
    }

    func includes(_ node: DiskUsageNode) -> Bool {
        switch self {
        case .all: true
        case .folders: node.kind == .folder
        case .files: node.kind == .file || node.kind == .smallFiles
        }
    }
}
