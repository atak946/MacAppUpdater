import Foundation
import MaintenanceCore
import SwiftUI

/// Settings › General › Cleanup: items excluded with "Don't Suggest Again", each removable.
/// Shares `UserDefaults.standard` with `CleanupModel`'s store; a removed path shows up again on the next scan.
struct CleanupSettingsSection: View {
    var store = CleanupExclusionStore()

    @State private var paths: [String] = []

    var body: some View {
        Section {
            if paths.isEmpty {
                Text("No items are hidden from Cleanup.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(paths, id: \.self, content: row)
                Button("Remove All", role: .destructive) { update { store.removeAll() } }
            }
        } header: {
            Text("Cleanup")
        } footer: {
            SettingsFootnote("Items you chose not to see again in Cleanup. Remove one to have it suggested on the next scan.")
        }
        .onAppear(perform: reload)
    }

    private func row(_ path: String) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: (path as NSString).abbreviatingWithTildeInPath)
                .font(.system(.callout, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(path)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(role: .destructive) { update { store.remove(path) } } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Suggest again")
            .accessibilityLabel(Text("Suggest \((path as NSString).lastPathComponent) again"))
        }
    }

    private func update(_ change: () -> Void) {
        change()
        reload()
    }

    private func reload() {
        paths = store.paths
    }
}
