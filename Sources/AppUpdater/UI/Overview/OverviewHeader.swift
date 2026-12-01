import AppUpdaterCore
import SwiftUI

/// Large title, one verdict sentence ("5 things need you — start with …") and the page's actions.
struct OverviewHeader: View {
    let viewModel: UpdatesViewModel
    /// Open items, most urgent first.
    let openTasks: [OverviewTask]

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.l) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Overview")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                verdict
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Theme.Spacing.l)
        }
        // Check Now / Update All live in the window toolbar, like the demo.
        .windowToolbar { actions }
    }

    // MARK: Verdict

    private var verdict: Text {
        switch viewModel.state {
        case .idle, .scanning: return Text("Looking over your Mac…")
        case .checking where openTasks.isEmpty: return Text("Checking for updates…")
        case .failed(let message) where openTasks.isEmpty: return Text(message)
        default: break
        }
        let mood = openTasks.contains { $0.severity == .critical }
            ? Text("Your Mac needs attention.") : Text("Your Mac is in good shape.")
        guard let first = openTasks.first else {
            return mood + Text(verbatim: " ") + Text("Nothing needs you").fontWeight(.medium)
                .foregroundStyle(Theme.Palette.textPrimary) + Text(" right now.")
        }
        let count = openTasks.count == 1
            ? String(localized: "1 thing needs you") : String(localized: "\(openTasks.count) things need you")
        var lead = Text(first.lead)
        if first.severity == .critical {
            lead = lead.fontWeight(.medium).foregroundStyle(Theme.Palette.danger)
        }
        return mood + Text(verbatim: " ")
            + Text(count).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
            + Text(verbatim: " — ") + Text("start with") + Text(verbatim: " ") + lead + Text(verbatim: ".")
    }

    // MARK: Actions

    var actions: some View {
        HStack(spacing: Theme.Spacing.s) {
            Button {
                Task { await viewModel.refresh() }
            } label: {
                Label(viewModel.isBusy ? "Checking…" : "Check Now", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.secondary)
            .disabled(viewModel.isBusy)
            .help("Check everything again (⌘R)")
            Button {
                Task { await viewModel.installAll() }
            } label: {
                HStack(spacing: 6) {
                    Text("Update All")
                    Text(verbatim: "\(viewModel.installableUpdates.count)").fontWeight(.regular).opacity(0.75)
                }
            }
            .buttonStyle(.primary)
            .disabled(viewModel.installableUpdates.isEmpty)
            .help("Install all ready updates")
        }
        .padding(.top, 4)
    }
}
