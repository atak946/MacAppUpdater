import AppUpdaterCore
import SwiftUI

/// Toolbar primary (demo `[data-update-btn]`): "Update All", or "Update Selected 6" while rows (apps
/// or command-line tools) are checked. Reads the page's ids and selection through bindings so the
/// published toolbar stays live.
struct UpdatesInstallButton: View {
    let viewModel: UpdatesViewModel
    var formulaeModel: FormulaeModel?
    @Binding var pageIDs: Set<AvailableUpdate.ID>
    @Binding var selection: Set<AvailableUpdate.ID>

    @State private var isInstalling = false

    var body: some View {
        let count = selectedCount
        Button(action: install) {
            if count == 0 {
                Text("Update All")
            } else {
                HStack(spacing: 5) {
                    Text("Update Selected")
                    Text(verbatim: "\(count)").fontWeight(.regular).opacity(0.75)
                }
            }
        }
        .buttonStyle(.primary)
        .disabled(isEmpty || isInstalling || (formulaeModel?.isBatchRunning ?? false))
        .help(helpText)
    }

    private var pageUpdates: [AvailableUpdate] {
        viewModel.updates.filter { pageIDs.contains($0.id) }
    }

    /// Installable updates limited to the ones this page shows (a source filter may apply).
    private var installable: [AvailableUpdate] {
        viewModel.installableUpdates.filter { pageIDs.contains($0.id) }
    }

    /// Checked updates still waiting, in list order.
    private var selectedUpdates: [AvailableUpdate] {
        pageUpdates.filter { selection.contains($0.id) && UpdatesListView.isSelectable(viewModel.installState(for: $0)) }
    }

    private var selectedFormulae: [OutdatedFormula] { formulaeModel?.selectedFormulae ?? [] }

    private var selectedCount: Int { selectedUpdates.count + selectedFormulae.count }

    private var isEmpty: Bool {
        selectedCount == 0 && installable.isEmpty && (formulaeModel?.upgradable.isEmpty ?? true)
    }

    private var helpText: String {
        if selectedCount > 0 {
            return String(localized: "Install the \(selectedCount) checked updates one after another")
        }
        let total = installable.count + (formulaeModel?.upgradable.count ?? 0)
        return total == 0
            ? String(localized: "These updates need your attention one by one")
            : String(localized: "Install \(total) updates one after another")
    }

    /// Sequential, to avoid competing disk images; Homebrew runs after the apps.
    private func install() {
        let isSelection = selectedCount > 0
        let queue = isSelection ? selectedUpdates : installable
        isInstalling = true
        Task {
            for update in queue {
                await viewModel.install(update)
                selection.remove(update.id)
            }
            if isSelection {
                await formulaeModel?.upgradeSelected()
            } else {
                await formulaeModel?.upgradeAll()
            }
            isInstalling = false
        }
    }
}
