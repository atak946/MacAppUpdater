import AppKit
import AppUpdaterCore
import SwiftUI

/// The regular app window: Overview home, sidebar filters, updates list and installed apps table.
struct MainWindowView: View {
    let viewModel: UpdatesViewModel
    let formulaeModel: FormulaeModel
    let cleanupModel: CleanupModel
    let startupModel: StartupModel
    let diskUsageModel: DiskUsageModel
    let securityModel: SecurityModel
    let monitorModel: MonitorModel
    /// Lets Coverage map an app to a GitHub repository in place.
    var githubMappings: GitHubMappingDependencies?
    /// Export/import of the app list on All Apps.
    var migrationModel: MigrationModel?

    @State private var selection: SidebarItem?
    /// Pages visited before / after the current one, for the toolbar's back and forward buttons.
    @State private var backStack: [SidebarItem] = []
    @State private var forwardStack: [SidebarItem] = []
    @State private var isNavigatingHistory = false
    @State private var toolbarSlot = PageToolbarSlot()
    @AppStorage("window.sidebarCollapsed") private var isSidebarCollapsed = false
    @State private var detailApp: InstalledApp?
    @State private var mappingApp: InstalledApp?

    /// `initialSelection` opens a page other than Overview (README screenshots); nil honours `-UIInitialPage`.
    init(
        viewModel: UpdatesViewModel,
        formulaeModel: FormulaeModel,
        cleanupModel: CleanupModel,
        startupModel: StartupModel,
        diskUsageModel: DiskUsageModel,
        securityModel: SecurityModel,
        monitorModel: MonitorModel,
        githubMappings: GitHubMappingDependencies? = nil,
        migrationModel: MigrationModel? = nil,
        initialSelection: SidebarItem? = nil
    ) {
        self.viewModel = viewModel
        self.formulaeModel = formulaeModel
        self.cleanupModel = cleanupModel
        self.startupModel = startupModel
        self.diskUsageModel = diskUsageModel
        self.securityModel = securityModel
        self.monitorModel = monitorModel
        self.githubMappings = githubMappings
        self.migrationModel = migrationModel
        _selection = State(initialValue: initialSelection ?? SidebarItem.launchArgument ?? .overview)
    }

    var body: some View {
        // GeometryReader takes the proposed size without measuring its content, so AppKit's
        // per-update minimum-size query stops laying out the whole page a second time.
        GeometryReader { _ in
            windowContent
        }
        .frame(minWidth: 900, minHeight: 600)
        .background(shortcuts)
        .background(WindowChromeConfigurator())
        .sheet(item: $detailApp) { app in
            AppDetailView(app: app, viewModel: viewModel)
        }
        .sheet(item: $mappingApp) { app in
            if let githubMappings {
                GitHubMappingSheet(app: app, installedApps: viewModel.installedApps, dependencies: githubMappings)
            }
        }
        .actionErrorAlert(viewModel)
        .onChange(of: selection) { old, _ in recordNavigation(from: old) }
        // Page requested from outside the window, e.g. a cleanup notification click.
        .onChange(of: MainWindowRouter.shared.requestedPage, initial: true) { _, page in
            guard let page else { return }
            selection = page
            MainWindowRouter.shared.requestedPage = nil
        }
        .task {
            if viewModel.state == .idle { await viewModel.refresh() }
        }
    }

    private var windowContent: some View {
        // Sidebar, top bar and page are placed by `MainWindowLayout`, never measured: an HStack/VStack
        // asks each child for its minimum and maximum size to share space, and for a page that is a
        // ScrollView that meant laying out its whole content (all rows and text) at zero and infinite
        // sizes on every model update, ~1 s of main-thread layout while a check was running.
        // The top bar sits outside the transitioning page so it never doubles during a switch
        // (not `safeAreaInset` either: the inset re-measures the whole page on every update).
        MainWindowLayout(sidebarWidth: isSidebarCollapsed ? 0 : 220) {
            GlassSidebar(
                viewModel: viewModel,
                formulaeModel: formulaeModel,
                securityModel: securityModel,
                selection: $selection,
                onToggleSidebar: { withAnimation(Theme.Motion.content) { isSidebarCollapsed = true } }
            )
            .opacity(isSidebarCollapsed ? 0 : 1)
            ZStack {
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(selection)
                    .transition(.opacity)
            }
            .animation(.easeOut(duration: 0.16), value: selection)
            // Last, so it draws over page backgrounds that extend into the title bar's safe area.
            topBar
        }
        .scrollContentBackground(.hidden)
        // Static: an animated backdrop forces every glass surface to re-blur each frame.
        .background { AppBackdrop(isAnimated: false).ignoresSafeArea() }
        .environment(\.isOnBackdrop, true)
        .environment(\.pageToolbarSlot, toolbarSlot)
        .ignoresSafeArea(.container, edges: .top)
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .overview {
        case .overview:
            OverviewView(
                viewModel: viewModel,
                formulaeModel: formulaeModel,
                securityModel: securityModel,
                cleanupModel: cleanupModel,
                startupModel: startupModel,
                monitorModel: monitorModel,
                onNavigate: { selection = $0 },
                onSelectHistory: showDetail(for:)
            )
        case .allApps:
            InstalledAppsTable(viewModel: viewModel, apps: viewModel.installedApps, migrationModel: migrationModel)
        case .updates:
            UpdatesListView(viewModel: viewModel, updates: viewModel.updates, formulaeModel: formulaeModel)
        case .source(let kind):
            UpdatesListView(viewModel: viewModel, updates: viewModel.updates.filter { $0.source == kind })
        case .commandLineTools:
            FormulaeView(model: formulaeModel)
        case .insights:
            InsightsView(
                report: viewModel.insights,
                isLoading: viewModel.isLoadingInsights,
                appCount: viewModel.installedApps.count,
                progress: viewModel.insightsProgress,
                onSelectApp: { detailApp = $0 },
                onRefresh: { Task { await viewModel.refreshInsights() } }
            )
            .task(id: viewModel.installedApps.count) { if viewModel.insights == nil { await viewModel.refreshInsights() } }
        case .coverage:
            CoverageView(viewModel: viewModel, actions: coverageActions)
        case .history:
            UpdateHistoryView(
                entries: viewModel.history,
                onClear: { Task { await viewModel.clearHistory() } },
                onSelect: showDetail(for:),
                actions: viewModel.historyPageActions(goToUpdates: { selection = .updates })
            )
        case .excluded:
            CoverageView(viewModel: viewModel, actions: coverageActions, initialTab: .excluded)
        case .cleanup:
            CleanupView(model: cleanupModel)
        case .diskUsage:
            DiskUsageView(model: diskUsageModel)
        case .system:
            SystemMonitorView(model: monitorModel, onShowProcesses: { selection = .processes })
        case .processes:
            ProcessesView(model: monitorModel)
        case .startup:
            StartupItemsView(model: startupModel)
        case .security:
            SecurityView(model: securityModel)
        }
    }

    private func showDetail(for entry: UpdateHistoryEntry) {
        detailApp = viewModel.installedApps.first { $0.bundleIdentifier == entry.bundleID }
    }

    private var coverageActions: CoverageActions {
        CoverageActions(
            mapGitHubRepo: { mappingApp = $0 },
            searchHomebrew: { viewModel.searchHomebrew(for: $0) },
            reportMissing: { app in Task { await viewModel.reportMissingApp(app) } },
            ignore: { viewModel.ignore($0) },
            selectApp: { detailApp = $0 }
        )
    }

    // MARK: Top bar

    /// Unified toolbar strip in the (hidden) title bar area: last check, refresh and Update All.
    private var topBar: some View {
        HStack(spacing: 6) {
            if isSidebarCollapsed {
                // Clear of the traffic lights, which stay at the window's top-left.
                Color.clear.frame(width: 70, height: 1)
                Button { withAnimation(Theme.Motion.content) { isSidebarCollapsed = false } } label: {
                    Image(systemName: "sidebar.left")
                }
                .buttonStyle(IconButtonStyle())
                .help("Show Sidebar (⌃⌘S)")
                .keyboardShortcut("s", modifiers: [.control, .command])
            }
            HStack(spacing: 0) {
                Button(action: goBack) { Image(systemName: "chevron.left") }
                    .buttonStyle(IconButtonStyle())
                    .disabled(backStack.isEmpty)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Back (⌘[)")
                Button(action: goForward) { Image(systemName: "chevron.right") }
                    .buttonStyle(IconButtonStyle())
                    .disabled(forwardStack.isEmpty)
                    .keyboardShortcut("]", modifiers: .command)
                    .help("Forward (⌘])")
            }
            Spacer(minLength: 6)
            // The page's own controls (search, primary action), published via `.windowToolbar`.
            if let pageItems = toolbarSlot.content {
                pageItems.layoutPriority(1)
            } else {
                refreshButton
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .frame(height: 52)
        .background(Theme.Palette.canvas)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5)
        }
    }

    /// Default toolbar action when the page publishes none of its own.
    var refreshButton: some View {
            Button {
                Task { await viewModel.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .symbolEffect(.pulse, options: .repeating, isActive: viewModel.isBusy)
            }
            .buttonStyle(IconButtonStyle())
            .disabled(viewModel.isBusy)
            .help("Check for updates (⌘R)")
    }

    private func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(selection ?? .overview)
        isNavigatingHistory = true
        selection = previous
    }

    private func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(selection ?? .overview)
        isNavigatingHistory = true
        selection = next
    }

    /// Records ordinary navigation; back/forward moves don't push.
    private func recordNavigation(from old: SidebarItem?) {
        if isNavigatingHistory {
            isNavigatingHistory = false
            return
        }
        backStack = Array((backStack + [old ?? .overview]).suffix(30))
        forwardStack = []
    }

    /// Pages that don't bind ⌘R themselves (rescan, reveal, retry…) keep the global "Check for Updates".
    private var pageUsesGlobalRefresh: Bool {
        switch selection ?? .overview {
        case .overview, .updates, .source, .coverage, .excluded: true
        default: false
        }
    }

    /// Window-wide keyboard shortcuts that used to live on toolbar buttons.
    private var shortcuts: some View {
        // Pages with their own ⌘R ("Check Again") take the shortcut over.
        Button("Check for Updates") { Task { await viewModel.refresh() } }
            .keyboardShortcut("r")
            .disabled(viewModel.isBusy || !pageUsesGlobalRefresh)
            .hidden()
            .accessibilityHidden(true)
    }

}

// MARK: - Sidebar

enum SidebarItem: Hashable {
    case overview
    case updates
    case allApps
    case commandLineTools
    case insights
    case coverage
    case history
    case source(UpdateSourceKind)
    case excluded
    case cleanup
    case diskUsage
    case system
    case processes
    case startup
    case security

    var title: String {
        switch self {
        case .overview: String(localized: "Overview")
        case .updates: String(localized: "Updates")
        case .allApps: String(localized: "Applications")
        case .commandLineTools: String(localized: "Command Line Tools")
        case .insights: String(localized: "Insights")
        case .coverage: String(localized: "Coverage")
        case .history: String(localized: "History")
        case .source(let kind): kind.displayName
        case .excluded: String(localized: "Excluded")
        case .cleanup: String(localized: "Cleanup")
        case .diskUsage: String(localized: "Disk Usage")
        case .system: String(localized: "System")
        case .processes: String(localized: "Processes")
        case .startup: String(localized: "Startup Items")
        case .security: String(localized: "Security")
        }
    }

    /// `-UIInitialPage history` on the command line opens that page (screenshots, UI tests).
    static var launchArgument: SidebarItem? {
        switch UserDefaults.standard.string(forKey: "UIInitialPage") {
        case "updates": .updates
        case "allApps": .allApps
        case "commandLineTools": .commandLineTools
        case "insights": .insights
        case "coverage": .coverage
        case "history": .history
        case "excluded": .excluded
        case "cleanup": .cleanup
        case "diskUsage": .diskUsage
        case "system": .system
        case "processes": .processes
        case "startup": .startup
        case "security": .security
        default: nil
        }
    }

    /// Outline glyph in the sidebar, matching the demo's 1.5 pt line icons.
    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .updates: "arrow.down.circle"
        case .allApps: "a.square"
        case .commandLineTools: "apple.terminal"
        case .insights: "chart.bar"
        case .coverage: "checkmark.circle"
        case .history: "clock.arrow.circlepath"
        case .source(let kind): kind.symbol
        case .excluded: "eye.slash"
        case .cleanup: "paintbrush"
        case .diskUsage: "chart.pie"
        case .system: "cpu"
        case .processes: "chart.bar"
        case .startup: "power"
        case .security: "shield"
        }
    }

    /// System Settings style tile color; every destination gets its own.
    var tint: Color {
        switch self {
        case .overview: Theme.Palette.brand
        case .updates: Theme.Palette.info
        case .allApps: .teal
        case .commandLineTools: Color(white: 0.42)
        case .insights: .purple
        case .coverage: .mint
        case .history: Theme.Palette.warning
        case .source(let kind): kind.tint
        case .excluded: Color(white: 0.5)
        case .cleanup: Theme.Palette.brandSecondary
        case .diskUsage: DiskUsageStyle.tint
        case .system: Theme.Palette.brandTertiary
        case .processes: Theme.Palette.success
        case .startup: Theme.Palette.warning
        case .security: Theme.Palette.info
        }
    }
}

extension UpdateSourceKind {
    var displayName: String {
        switch self {
        case .sparkle: "Sparkle"
        case .homebrew: "Homebrew"
        case .github: "GitHub"
        case .appStore: "App Store"
        case .electron: "Electron"
        case .vendor: String(localized: "Vendor")
        }
    }

    var symbol: String {
        switch self {
        case .sparkle: "sparkles"
        case .homebrew: "mug"
        case .github: "chevron.left.forwardslash.chevron.right"
        case .appStore: "bag"
        case .electron: "atom"
        case .vendor: "building.2"
        }
    }

    /// Sidebar tile color for the source.
    var tint: Color {
        switch self {
        case .sparkle: .pink
        case .homebrew: .brown
        case .github: Color(white: 0.4)
        case .appStore: .blue
        case .electron: .cyan
        case .vendor: .indigo
        }
    }
}

/// Places the sidebar (fixed width, full height), the top bar (its own height) and the page (the rest)
/// without asking the page for its size, so a scrolling page is laid out once, at its final size.
private struct MainWindowLayout: Layout {
    let sidebarWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // Takes whatever the window offers; the window's minimum size comes from the outer frame.
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: sidebarWidth, height: 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let (sidebar, page, topBar) = (subviews[0], subviews[1], subviews[2])
        let pageX = bounds.minX + sidebarWidth
        let pageWidth = max(0, bounds.width - sidebarWidth)
        sidebar.place(
            at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: sidebarWidth, height: bounds.height)
        )
        let barHeight = topBar.sizeThatFits(ProposedViewSize(width: pageWidth, height: nil)).height
        topBar.place(
            at: CGPoint(x: pageX, y: bounds.minY), anchor: .topLeading,
            proposal: ProposedViewSize(width: pageWidth, height: barHeight)
        )
        page.place(
            at: CGPoint(x: pageX, y: bounds.minY + barHeight), anchor: .topLeading,
            proposal: ProposedViewSize(width: pageWidth, height: max(0, bounds.height - barHeight))
        )
    }
}
