import SwiftUI

/// The page's window-toolbar controls (demo `#page-coverage .toolbar`): the Coverage / Excluded tabs
/// right after back / forward, then search, check again and the inspector toggle on the right.
/// Published once via `.windowToolbar`, so everything it shows is read from observable state.
struct CoverageToolbar: View {
    @Bindable var page: CoveragePageState
    let viewModel: UpdatesViewModel
    let onRefresh: () -> Void

    @Environment(\.coverageDemoData) private var demoData

    private var rules: [ExcludedRule] { demoData?.rules ?? ExcludedRuleBuilder.rules(viewModel: viewModel) }

    var body: some View {
        HStack(spacing: 6) {
            CoverageSegmented<CoverageTab>(
                items: [
                    .init(option: .coverage, title: String(localized: "Coverage"), shortcut: "1"),
                    .init(option: .excluded, title: String(localized: "Excluded"),
                          count: rules.isEmpty ? nil : rules.count, shortcut: "2"),
                ],
                selection: page.tab
            ) { tab in withAnimation(Theme.Motion.content) { page.show(tab) } }
            .padding(.leading, 6)
            .help(String(localized: "Coverage ⌘1 · Excluded ⌘2"))
            Spacer(minLength: 6)
            GlassSearchField(prompt: searchPrompt, text: $page.search, width: 220)
                .padding(.trailing, 4)
            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .symbolEffect(.pulse, options: .repeating, isActive: viewModel.isBusy)
            }
            .buttonStyle(IconButtonStyle())
            .disabled(viewModel.isBusy)
            .help("Check again (⌘R)")
            Button { withAnimation(Theme.Motion.content) { page.showsInspector.toggle() } } label: {
                Image(systemName: "sidebar.right")
            }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("i", modifiers: [.option, .command])
            .help(page.showsInspector ? "Hide inspector (⌥⌘I)" : "Show inspector (⌥⌘I)")
            .padding(.leading, 4)
        }
        // Takes the toolbar's free space so the tabs sit next to back / forward, like the demo.
        .layoutPriority(1)
    }

    private var searchPrompt: String {
        page.tab == .coverage ? String(localized: "Search apps or sources") : String(localized: "Search excluded apps")
    }
}
