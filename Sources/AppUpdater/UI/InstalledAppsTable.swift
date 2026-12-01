import AppKit
import AppUpdaterCore
import SwiftUI

/// Applications page (docs/ideas/ui-redesign/pages/applications.html): every scanned app with its
/// version and update status, status segments, Filters and Sort, and an inspector for the selected app.
struct InstalledAppsTable: View {
    let viewModel: UpdatesViewModel
    let apps: [InstalledApp]
    /// Export/import of the app list for a new Mac; the menu is hidden when nil.
    var migrationModel: MigrationModel?

    @AppStorage("allApps.filter") private var filter: AppListFilter = .all
    @AppStorage("allApps.sort") private var sort: AppListSort = .name
    /// `""` any source, `"none"` no update source, else an `UpdateSourceKind` raw value.
    @AppStorage("allApps.source") private var sourceFilter = ""
    @AppStorage("allApps.intelOnly") private var intelOnly = false
    @AppStorage("allApps.showsInspector") private var showsInspector = true
    @State private var searchText = ""
    @State private var selectedID: String? = ApplicationsScreenshotState.selectedID
    /// Kept out of this view's own state so hovering re-draws only the affected rows, not the filtered list.
    @State private var hover = ApplicationsRowHover()
    @State private var uninstallApp: InstalledApp?
    @State private var revertApp: InstalledApp?
    @FocusState private var isListFocused: Bool

    var body: some View {
        let visible = visibleApps
        let selected = resolvedSelection(in: visible)
        HStack(spacing: 0) {
            listPane(visible: visible, selected: selected)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if showsInspector {
                inspector(for: selected)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.content, value: showsInspector)
        .background(Theme.Palette.canvas)
        .windowToolbar {
            ApplicationsToolbar(
                viewModel: viewModel, migrationModel: migrationModel,
                search: $searchText, showsInspector: $showsInspector
            )
        }
        // Architecture comes from Insights; analyze on demand when the filter needs it.
        .task(id: intelOnly) {
            if intelOnly, viewModel.insights == nil, !viewModel.isLoadingInsights { await viewModel.refreshInsights() }
        }
        .sheet(item: $uninstallApp) { app in
            uninstallSheet(for: app)
        }
        .revertConfirmation(appName: revertApp?.name ?? "", isPresented: isConfirmingRevert) {
            if let app = revertApp { Task { await viewModel.revertToPreviousVersion(app) } }
        }
    }

    // MARK: List pane

    private func listPane(visible: [InstalledApp], selected: InstalledApp?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(title: String(localized: "Applications"), summary: summary)
                .padding(.bottom, -4)
            ApplicationsFilterBar(
                filter: $filter, sort: $sort, sourceFilter: $sourceFilter, intelOnly: $intelOnly,
                count: { count(for: $0) }
            )
            ApplicationsColumnHeader(sort: $sort, shownCount: isNarrowed ? visible.count : nil)
            if visible.isEmpty {
                emptyList
                Spacer(minLength: 0)
            } else {
                rowList(visible: visible, selected: selected)
            }
        }
    }

    @ViewBuilder
    private var emptyList: some View {
        if apps.isEmpty {
            ApplicationsEmptyView(
                symbol: "square.grid.2x2",
                title: viewModel.isBusy ? String(localized: "Looking for apps…") : String(localized: "No apps found"),
                message: String(localized: "Apps in /Applications and ~/Applications show up here.")
            )
        } else {
            ApplicationsNoMatchView(query: searchText.trimmingCharacters(in: .whitespaces), onClear: clearFilters)
        }
    }

    private func rowList(visible: [InstalledApp], selected: InstalledApp?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, app in
                        ApplicationsRowSlot(
                            hover: hover, appID: app.id, previousID: index > 0 ? visible[index - 1].id : nil,
                            selectedID: selected?.id
                        ) { isHovered, showsSeparator in
                            row(for: app, isSelected: app.id == selected?.id, isHovered: isHovered, showsSeparator: showsSeparator)
                        }
                        .id(app.id)
                    }
                }
                .padding(EdgeInsets(top: 4, leading: 20, bottom: 28, trailing: 20))
            }
            .focusable()
            .focused($isListFocused)
            .focusEffectDisabled()
            .onKeyPress(.downArrow) { move(by: 1, in: visible, proxy: proxy) }
            .onKeyPress(.upArrow) { move(by: -1, in: visible, proxy: proxy) }
            .onKeyPress(keys: ["i", "r", .delete], phases: .down) { press in
                handleCommand(press, selected: selected)
            }
        }
    }

    private func row(for app: InstalledApp, isSelected: Bool, isHovered: Bool, showsSeparator: Bool) -> some View {
        InstalledAppRow(
            model: InstalledAppRowModel(
                app: app,
                icon: viewModel.icon(for: app),
                newVersion: viewModel.listNewVersion(for: app),
                status: viewModel.listStatus(for: app),
                statusSubtitle: viewModel.listStatusSubtitle(for: app),
                warnings: viewModel.warnings(for: app),
                isOrganizationLocked: viewModel.isIgnoreLocked(app.bundleIdentifier)
            ),
            isSelected: isSelected,
            isHovered: isHovered,
            showsSeparator: showsSeparator,
            onHover: { [hover] isHovering in
                if isHovering { hover.id = app.id } else if hover.id == app.id { hover.id = nil }
            },
            onSelect: { select(app) },
            onShowDetails: { showDetails(app) },
            menu: { menu(for: app) }
        )
        .contextMenu { menu(for: app) }
    }

    private func menu(for app: InstalledApp) -> ApplicationsRowMenu {
        ApplicationsRowMenu(
            app: app, viewModel: viewModel,
            onShowDetails: { showDetails(app) },
            onRevert: { revertApp = app },
            onUninstall: { uninstallApp = app }
        )
    }


    // MARK: Inspector

    @ViewBuilder
    private func inspector(for app: InstalledApp?) -> some View {
        if let app {
            AppInspector(
                app: app, viewModel: viewModel,
                actions: AppInspectorActions(uninstall: { uninstallApp = $0 }, revert: { revertApp = $0 })
            )
            .id(app.id)
        } else {
            ApplicationsInspectorPlaceholder()
        }
    }

    private func uninstallSheet(for app: InstalledApp) -> UninstallSheet {
        var sheet = makeUninstallSheet(for: app, viewModel: viewModel)
        sheet.checkRunning = { [viewModel] in await viewModel.isAppOpen(app) }
        return sheet
    }

    // MARK: Summary

    /// "**48 apps** on this Mac · **10** have updates · 3 need attention" (the last in amber).
    private var summary: Text {
        let withUpdates = count(for: .updates, in: apps)
        let issues = count(for: .issues, in: apps)
        let total = apps.count == 1 ? String(localized: "1 app") : String(localized: "\(apps.count) apps")
        var text = Text(total).fontWeight(.medium).foregroundColor(Theme.Palette.textPrimary)
            + Text(String(localized: " on this Mac · "))
            + Text(verbatim: "\(withUpdates)").fontWeight(.medium).foregroundColor(Theme.Palette.textPrimary)
            + Text(withUpdates == 1 ? String(localized: " has updates") : String(localized: " have updates"))
        if issues > 0 {
            let attention = issues == 1 ? String(localized: "1 needs attention") : String(localized: "\(issues) need attention")
            text = text + Text(verbatim: " · ") + Text(attention).fontWeight(.medium).foregroundColor(Theme.Palette.warning)
        }
        return text
    }

    // MARK: Data

    private var visibleApps: [InstalledApp] {
        searchedApps.filter { viewModel.listMatches($0, filter: filter) }
            .sorted { viewModel.listOrders($0, before: $1, by: sort) }
    }

    /// Apps matching the toolbar search (name, bundle ID, version), the source menu and the
    /// Intel-only toggle; the segment counts are taken over this set.
    private var searchedApps: [InstalledApp] {
        let intelOnlyIDs = intelOnly ? Set(viewModel.insights?.intelOnlyApps.map(\.app.bundleIdentifier) ?? []) : []
        return SearchQuery(searchText).filter(apps) { app in
            [app.name, app.bundleIdentifier, app.shortVersion, viewModel.update(for: app)?.newVersion]
        }
        .filter { app in
            matchesSource(app) && (!intelOnly || intelOnlyIDs.contains(app.bundleIdentifier))
        }
    }

    private var isNarrowed: Bool {
        filter != .all || !sourceFilter.isEmpty || intelOnly || !SearchQuery(searchText).isEmpty
    }

    private func matchesSource(_ app: InstalledApp) -> Bool {
        switch sourceFilter {
        case "": true
        case "none": viewModel.listSource(of: app) == nil
        default: viewModel.listSource(of: app)?.rawValue == sourceFilter
        }
    }

    private func count(for filter: AppListFilter) -> Int {
        count(for: filter, in: searchedApps)
    }

    private func count(for filter: AppListFilter, in apps: [InstalledApp]) -> Int {
        apps.reduce(0) { $0 + (viewModel.listMatches($1, filter: filter) ? 1 : 0) }
    }

    /// The stored selection while it is still listed, otherwise the first row.
    private func resolvedSelection(in visible: [InstalledApp]) -> InstalledApp? {
        if let selectedID, let app = visible.first(where: { $0.id == selectedID }) { return app }
        return visible.first
    }

    private var isConfirmingRevert: Binding<Bool> {
        Binding(get: { revertApp != nil }, set: { if !$0 { revertApp = nil } })
    }

    // MARK: Actions

    private func select(_ app: InstalledApp) {
        selectedID = app.id
        isListFocused = true
    }

    /// "Show Details" (⌘I): select the app and make sure the inspector is open.
    private func showDetails(_ app: InstalledApp) {
        select(app)
        showsInspector = true
    }

    private func clearFilters() {
        searchText = ""
        filter = .all
        sourceFilter = ""
        intelOnly = false
    }

    private func move(by step: Int, in visible: [InstalledApp], proxy: ScrollViewProxy) -> KeyPress.Result {
        guard !visible.isEmpty else { return .ignored }
        let current = resolvedSelection(in: visible).flatMap { app in visible.firstIndex { $0.id == app.id } } ?? 0
        let next = visible[min(max(current + step, 0), visible.count - 1)]
        selectedID = next.id
        withAnimation(Theme.Motion.hover) { proxy.scrollTo(next.id) }
        return .handled
    }

    /// ⌘I details, ⌘R reveal, ⌘⌫ uninstall — only while the list has focus, so text fields keep theirs.
    private func handleCommand(_ press: KeyPress, selected: InstalledApp?) -> KeyPress.Result {
        guard press.modifiers == .command, let app = selected else { return .ignored }
        switch press.key {
        case "i": showDetails(app)
        case "r": viewModel.revealInFinder(app)
        case .delete:
            guard viewModel.canUninstall(app) else { return .ignored }
            uninstallApp = app
        default: return .ignored
        }
        return .handled
    }
}

/// The hovered row, observed only by the rows themselves.
@MainActor
@Observable
final class ApplicationsRowHover {
    var id: String?
}

/// One row that reads the hover state, so a hover change re-draws rows but not the page.
/// Hairlines hide next to the hovered and the selected row (`.arow:hover + .arow::before`).
private struct ApplicationsRowSlot<Content: View>: View {
    let hover: ApplicationsRowHover
    let appID: String
    let previousID: String?
    let selectedID: String?
    @ViewBuilder let content: (_ isHovered: Bool, _ showsSeparator: Bool) -> Content

    var body: some View {
        let highlighted: Set<String?> = [hover.id, selectedID]
        let showsSeparator = previousID.map { !highlighted.contains($0) && !highlighted.contains(appID) } ?? false
        content(hover.id == appID, showsSeparator)
    }
}

/// Render-only: the app the demo shows selected. Nil in the real app (the first row is selected).
@MainActor
enum ApplicationsScreenshotState {
    static var selectedID: String?
}
