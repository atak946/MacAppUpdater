import AppKit
import AppUpdaterCore
import SwiftUI

/// Right-hand panel for the focused update (demo `.inspector`, 276 pt): hero, facts, what's new,
/// and its own Update / Skip Version with keyboard hints.
struct UpdatesInspector: View {
    let update: AvailableUpdate
    let viewModel: UpdatesViewModel
    /// ⌘U belongs to the selection bar while rows are checked.
    var ownsUpdateShortcut = true

    @State private var isRunning = false

    static let width: CGFloat = 276

    var body: some View {
        InspectorLayout {
            InspectorHero(title: update.app.name, subtitle: subtitle) {
                Image(nsImage: viewModel.icon(for: update.app))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 64, height: 64)
            } badge: {
                badge
            }
            InspectorFacts(rows: facts)
            whatsNewHeader
            ReleaseNotesBulletList(notes: update.releaseNotes, loader: viewModel.releaseNotesLoader)
                .padding(.bottom, 4)
        } footer: {
            footer
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
        .task(id: update.id) { isRunning = await viewModel.isRunning(update.app) }
    }

    /// "Google LLC · Google Software Update": vendor (when known) and who installs it.
    private var subtitle: String {
        let vendor = viewModel.services.vendorName(update)
        let updater = viewModel.updaterName(for: update)
        if let vendor, vendor != updater { return "\(vendor) · \(updater)" }
        return ([updater] + [viewModel.relativeReleaseLabel(for: update)].compactMap { $0 }).joined(separator: " · ")
    }

    @ViewBuilder
    private var badge: some View {
        if viewModel.isActivelyExploited(update) {
            DemoBadge(title: String(localized: "Actively exploited"), symbol: "shield.lefthalf.filled", tint: Theme.Palette.danger)
        } else if update.securityInfo != nil {
            DemoBadge(title: String(localized: "Security update"), symbol: "shield.lefthalf.filled", tint: Theme.Palette.danger)
        } else if let reason = viewModel.attentionReason(for: update) {
            DemoBadge(title: reason, symbol: viewModel.attentionSymbol(for: update), tint: Theme.Palette.warning)
        }
    }

    private var facts: [InspectorFacts.Row] {
        var rows: [InspectorFacts.Row] = [
            .init(label: String(localized: "Installed"), value: update.app.shortVersion),
            .init(label: String(localized: "Available"), value: update.newVersion),
        ]
        if let size = viewModel.downloadSizeText(for: update) {
            rows.append(.init(label: String(localized: "Download"), value: size))
        }
        if let released = viewModel.releasedFactLabel(for: update) {
            rows.append(.init(label: String(localized: "Released"), value: released))
        }
        rows.append(.init(label: String(localized: "Restart"), value: isRunning
            ? String(localized: "Relaunches \(update.app.name)")
            : String(localized: "Not needed")))
        return rows
    }

    /// `.insp-h`: "What's new" with the release-notes link.
    private var whatsNewHeader: some View {
        HStack {
            Text("What's new").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Spacer(minLength: 0)
            if let url = notesURL {
                DemoLinkButton(title: String(localized: "Release notes")) { NSWorkspace.shared.open(url) }
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var notesURL: URL? {
        if let url = update.releaseNotesURL { return url }
        if case .remote(let url) = update.releaseNotes { return url }
        return nil
    }

    @ViewBuilder
    private var footer: some View {
        InspectorButtonRow {
            primaryAction
            Button(String(localized: "Skip Version")) { viewModel.skipVersion(of: update) }
                .buttonStyle(.secondary)
                .disabled(!UpdatesListView.isSelectable(viewModel.installState(for: update)))
                .help(String(localized: "Hide this version; the next release shows up again"))
        }
        InspectorHints(hints: [
            (["↑", "↓"], String(localized: "move")),
            (["space"], String(localized: "notes")),
            (["⌘U"], String(localized: "update")),
        ])
    }

    @ViewBuilder
    private var primaryAction: some View {
        let row = UpdateRowView(update: update, viewModel: viewModel)
            .tableActionOnly(title: String(localized: "Update \(shortName)"), fillsWidth: true)
            .frame(maxWidth: .infinity)
        if ownsUpdateShortcut {
            row.keyboardShortcut("u", modifiers: .command)
        } else {
            row
        }
    }

    /// "Google Chrome" → "Chrome", like the demo's "Update Chrome"; one-word names stay whole.
    private var shortName: String {
        let words = update.app.name.split(separator: " ")
        guard words.count == 2, ["Google", "Microsoft", "Mozilla", "Adobe"].contains(String(words[0])) else {
            return update.app.name
        }
        return String(words[1])
    }
}
