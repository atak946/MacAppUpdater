import AppUpdaterCore
import SwiftUI

/// The app's home (Premium Mac "Overview"): verdict, a prioritized "Needs you" list across areas,
/// four health tiles, then storage, live activity, recent updates and startup items.
struct OverviewView: View {
    let viewModel: UpdatesViewModel
    let formulaeModel: FormulaeModel
    let securityModel: SecurityModel
    let cleanupModel: CleanupModel
    let startupModel: StartupModel
    let monitorModel: MonitorModel
    /// Switches the sidebar selection.
    let onNavigate: (SidebarItem) -> Void
    /// Opens the detail sheet for a history entry's app.
    let onSelectHistory: (UpdateHistoryEntry) -> Void

    /// "Not now" dismissals last for this session only.
    @State private var dismissedTaskIDs: Set<String> = []
    @State private var volume = VolumeCapacity.startupVolume()

    var body: some View {
        let tasks = visibleTasks
        let storage = storageSummary
        ScrollView {
            VStack(alignment: .leading, spacing: OverviewStyle.sectionGap) {
                OverviewHeader(viewModel: viewModel, openTasks: tasks.filter { !$0.isDone })
                    .padding(.top, 22)
                    .padding(.bottom, -4)
                OverviewNeedsYouSection(tasks: tasks, viewModel: viewModel) { dismissedTaskIDs.insert($0.id) }
                OverviewHealthRow(
                    viewModel: viewModel, securityModel: securityModel, monitorModel: monitorModel,
                    storage: storage, onNavigate: onNavigate
                )
                twoColumns {
                    OverviewStorageCard(storage: storage, cleanupModel: cleanupModel, onNavigate: onNavigate)
                } trailing: {
                    OverviewLiveCard(model: monitorModel)
                }
                twoColumns {
                    OverviewRecentCard(viewModel: viewModel, onNavigate: onNavigate, onSelect: onSelectHistory)
                } trailing: {
                    OverviewStartupCard(model: startupModel, onNavigate: onNavigate)
                }
            }
            .padding(.horizontal, OverviewStyle.pageInset)
            .padding(.bottom, 36)
            .frame(maxWidth: Theme.Spacing.contentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.automatic)
        .pageBackground()
        .monitorObservation(monitorModel, demand: .processes)
        .onAppear(perform: loadCheapData)
        .task { await startupModel.loadIfNeeded() }
        .task(id: viewModel.installedApps.count) { if viewModel.insights == nil { await viewModel.refreshInsights() } }
        .onChange(of: cleanupModel.state) { volume = VolumeCapacity.startupVolume() }
    }

    /// Equal-height pair of cards, as in the demo's two-column rows.
    private func twoColumns(
        @ViewBuilder leading: () -> some View, @ViewBuilder trailing: () -> some View
    ) -> some View {
        HStack(alignment: .top, spacing: OverviewStyle.columnGap) {
            leading().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            trailing().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Data

    private var visibleTasks: [OverviewTask] {
        OverviewTaskBuilder(
            viewModel: viewModel, formulaeModel: formulaeModel, securityModel: securityModel,
            cleanupModel: cleanupModel, startupModel: startupModel, navigate: onNavigate
        )
        .tasks()
        .filter { !dismissedTaskIDs.contains($0.id) }
    }

    private var storageSummary: OverviewStorage? {
        volume.map {
            OverviewStorage(
                volume: $0, applicationsBytes: viewModel.insights?.totalSizeInBytes,
                reclaimable: OverviewReclaimable(report: cleanupModel.report)
            )
        }
    }

    /// Read-only checks that are cheap enough to run on every first visit; never a cleanup scan.
    private func loadCheapData() {
        securityModel.runIfNeeded()
        volume = VolumeCapacity.startupVolume()
    }
}
