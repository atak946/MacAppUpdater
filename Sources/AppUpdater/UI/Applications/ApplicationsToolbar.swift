import AppUpdaterCore
import SwiftUI

/// The page's window-toolbar controls (demo: search "Search apps" ⌘F, Migrate menu, refresh, inspector toggle).
/// A view of its own so it re-reads the observable models after it is published to the toolbar.
struct ApplicationsToolbar: View {
    let viewModel: UpdatesViewModel
    let migrationModel: MigrationModel?
    @Binding var search: String
    @Binding var showsInspector: Bool

    var body: some View {
        GlassSearchField(prompt: String(localized: "Search apps"), text: $search, width: 220)
            .help("Matches names, bundle IDs and versions")
        if let migrationModel {
            MigrationMenu(model: migrationModel, installedApps: viewModel.installedApps)
        }
        Button { Task { await viewModel.refresh() } } label: {
            Image(systemName: "arrow.clockwise")
                .symbolEffect(.pulse, options: .repeating, isActive: viewModel.isBusy)
        }
        .buttonStyle(IconButtonStyle())
        .disabled(viewModel.isBusy)
        .help("Check for updates")
        Button { showsInspector.toggle() } label: { Image(systemName: "sidebar.right") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("i", modifiers: [.option, .command])
            .help(showsInspector ? "Hide inspector (⌥⌘I)" : "Show inspector (⌥⌘I)")
            .padding(.leading, 2)
    }
}
