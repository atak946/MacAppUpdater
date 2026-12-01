import AppUpdaterCore
import SwiftUI

/// Command Line Tools screen (docs/ideas/ui-redesign/pages/commandlinetools.html): outdated Homebrew
/// formulae grouped into Upgradable and Pinned, a batch card while brew works one tool at a time,
/// brew's output per row, and the loading, up to date, failed and no-Homebrew states.
struct FormulaeView: View {
    let model: FormulaeModel

    @State private var search = ""
    @AppStorage("formulae.filter") private var filter: FormulaFilter = .all

    /// The app accent; tools no longer get their own color.
    static let accent = Theme.Palette.brand

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.state == .idle || model.state == .loading {
                    FormulaeLoadingHead()
                } else {
                    DemoPageHead(title: String(localized: "Command Line Tools"), summary: FormulaeSummary(model: model).text)
                }
                content
            }
            .padding(.bottom, 96)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 420, minHeight: 300)
        .background(Theme.Palette.canvas)
        .overlay(alignment: .bottom) { selectionBar }
        .animation(Theme.Motion.content, value: model.isBatchRunning)
        .windowToolbar { FormulaeToolbar(model: model, search: $search) }
        .task { if model.state == .idle { await model.refresh() } }
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle, .loading:
            FormulaeSkeleton()
        case .unavailable:
            FormulaeStateCard(kind: .noHomebrew, onRecheck: recheck)
        case .failed(let message):
            FormulaeStateCard(kind: .failed(message), onRecheck: recheck)
        case .loaded:
            if model.formulae.isEmpty {
                FormulaeStateCard(kind: .upToDate, onRecheck: recheck)
            } else {
                list
            }
        }
    }

    private func recheck() {
        Task { await model.refresh() }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.isBatchRunning {
                FormulaeBatchCard(model: model).transition(.opacity.combined(with: .move(edge: .top)))
            }
            FormulaeFilterBar(filter: $filter) { option in model.formulae.count { option.includes($0) } }
                .padding(.top, model.isBatchRunning ? 14 : 2)
            let visible = visibleFormulae
            if visible.isEmpty {
                noMatch
            } else {
                let upgradable = visible.filter { !$0.pinned }
                let pinned = visible.filter(\.pinned)
                if !upgradable.isEmpty {
                    FormulaeSection(
                        model: model, title: String(localized: "Upgradable"),
                        hint: String(localized: "Upgraded one at a time by Homebrew"), formulae: upgradable
                    )
                }
                if !pinned.isEmpty {
                    FormulaeSection(
                        model: model, title: String(localized: "Pinned"),
                        hint: String(localized: "Run brew unpin to upgrade these"), formulae: pinned
                    )
                }
            }
        }
    }

    /// `.empty-row`: the search matched nothing.
    private var noMatch: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.Palette.textTertiary)
            Text("No tools match “\(search)”.").foregroundStyle(Theme.Palette.textSecondary)
            DemoLinkButton(title: String(localized: "Clear search")) { search = "" }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16)
        .frame(height: 54)
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private var visibleFormulae: [OutdatedFormula] {
        SearchQuery(search).filter(model.formulae.filter(filter.includes)) { formula in
            [formula.name, formula.currentVersion] + formula.installedVersions
        }
    }

    @ViewBuilder
    private var selectionBar: some View {
        let selected = model.selectedFormulae
        if model.state == .loaded, !selected.isEmpty, !model.isBatchRunning {
            FormulaeSelectionBar(
                selected: selected,
                onUpgrade: { Task { await model.upgradeSelected() } },
                onClear: model.clearSelection
            )
            .padding(.bottom, 18)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}

/// The page's toolbar: search, check again (⌘R) and the primary upgrade (⇧⌘U).
struct FormulaeToolbar: View {
    let model: FormulaeModel
    @Binding var search: String

    private var hasList: Bool { model.state == .loaded && !model.formulae.isEmpty }
    private var isLoading: Bool { model.state == .loading || model.state == .idle }

    var body: some View {
        GlassSearchField(prompt: String(localized: "Search tools"), text: $search)
        Button { Task { await model.refresh() } } label: {
            Image(systemName: "arrow.clockwise")
                .rotationEffect(.degrees(isLoading ? 360 : 0))
                .animation(isLoading ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: isLoading)
        }
        .buttonStyle(IconButtonStyle())
        .disabled(model.isBatchRunning || isLoading || model.isBusy)
        .keyboardShortcut("r", modifiers: .command)
        .help("Check again (⌘R)")
        upgradeButton
    }

    private var upgradeButton: some View {
        let selected = model.selectedFormulae
        return Button {
            Task { selected.isEmpty ? await model.upgradeAll() : await model.upgradeSelected() }
        } label: {
            HStack(spacing: 6) {
                if model.isBatchRunning {
                    Text("Upgrading…")
                } else if hasList {
                    Text(selected.isEmpty ? String(localized: "Upgrade All") : String(localized: "Upgrade Selected"))
                    Text(verbatim: "\(selected.isEmpty ? model.upgradable.count : selected.count)")
                        .fontWeight(.regular)
                        .opacity(0.75)
                } else {
                    Text("Upgrade All")
                }
            }
        }
        .buttonStyle(.primary)
        .disabled(!hasList || model.isBusy || model.upgradable.isEmpty)
        .keyboardShortcut("u", modifiers: [.shift, .command])
        .help(selected.isEmpty
            ? String(localized: "Runs brew upgrade for every unpinned formula, one at a time (⇧⌘U)")
            : String(localized: "Runs brew upgrade for the checked formulae, one at a time (⇧⌘U)"))
    }
}

/// `.page-head p` for each state.
@MainActor
struct FormulaeSummary {
    let model: FormulaeModel

    var text: Text {
        switch model.state {
        case .idle, .loading:
            return Text("Asking Homebrew which formulae are outdated…")
        case .unavailable:
            return Text("Homebrew formulae installed on this Mac.")
        case .failed:
            return Text("The last check didn’t finish.").foregroundStyle(Theme.Palette.warning).fontWeight(.medium)
                + Text(verbatim: " \(homebrewName) · ")
                + Text(verbatim: Self.brewPrefix).font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(Theme.Palette.textPrimary)
        case .loaded where model.formulae.isEmpty:
            return Text("Every formula is current.").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                + Text(verbatim: " \(homebrewName) · \(checkedText)")
        case .loaded:
            let count = model.upgradable.count
            let pinned = model.formulae.count { $0.pinned }
            let lead = count == 1 ? Text("1 formula") : Text("\(count) formulae")
            return lead.foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                + Text(" can be upgraded · \(pinned) pinned. Homebrew upgrades them one at a time.")
        }
    }

    /// "Homebrew 4.4.9", or just "Homebrew" when `brew --version` didn't answer.
    private var homebrewName: String {
        model.homebrewVersion.map { "Homebrew \($0)" } ?? "Homebrew"
    }

    /// "checked just now" for the first minute, then "checked 5 minutes ago".
    private var checkedText: String {
        guard let date = model.lastChecked else { return "" }
        if Date().timeIntervalSince(date) < 60 { return String(localized: "checked just now") }
        return String(localized: "checked \(date.formatted(.relative(presentation: .named)))")
    }

    /// Where brew lives on this Mac (Apple silicon or Intel prefix).
    static var brewPrefix: String {
        FileManager.default.fileExists(atPath: "/opt/homebrew/bin/brew") ? "/opt/homebrew" : "/usr/local"
    }
}

/// Narrows the outdated formulae list.
enum FormulaFilter: String, CaseIterable, Hashable {
    case all, upgradable, pinned

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .upgradable: String(localized: "Upgradable")
        case .pinned: String(localized: "Pinned")
        }
    }

    func includes(_ formula: OutdatedFormula) -> Bool {
        switch self {
        case .all: true
        case .upgradable: !formula.pinned
        case .pinned: formula.pinned
        }
    }
}

/// `.page-head` while brew answers: the summary with the demo's inline `.loading-note` spinner.
struct FormulaeLoadingHead: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Command Line Tools")
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.47)
                .foregroundStyle(Theme.Palette.textPrimary)
            HStack(spacing: 7) {
                DemoSpinner(tint: Theme.Palette.textSecondary)
                Text("Asking Homebrew which formulae are outdated…")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 22, leading: 28, bottom: 18, trailing: 28))
        .accessibilityElement(children: .combine)
    }
}
