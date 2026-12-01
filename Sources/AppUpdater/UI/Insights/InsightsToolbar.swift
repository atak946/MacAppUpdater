import SwiftUI

/// The page's window-toolbar controls (demo `.toolbar`): while analyzing only the busy note, in the
/// first-run state nothing, otherwise "Updated …", search, refresh (⌘R) and the inspector toggle (⌥⌘I).
struct InsightsToolbar: View {
    @Bindable var state: InsightsPageState
    let onRefresh: () -> Void

    var body: some View {
        switch state.phase {
        case .loading:
            HStack(spacing: 8) {
                InsightsSpinner()
                Text(busyText)
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.trailing, 6)
        case .firstRun:
            EmptyView()
        case .report:
            if let generatedAt = state.generatedAt {
                TimelineView(.everyMinute) { _ in
                    Text("Updated \(generatedAt.formatted(.relative(presentation: .named)))")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .lineLimit(1)
                        .padding(.trailing, 6)
                }
            }
            GlassSearchField(prompt: String(localized: "Search apps"), text: $state.search)
                .padding(.trailing, 4)
            Button(action: onRefresh) { Image(systemName: "arrow.clockwise") }
                .buttonStyle(IconButtonStyle())
                .keyboardShortcut("r", modifiers: .command)
                .help("Refresh (⌘R)")
            Button { state.showsInspector.toggle() } label: { Image(systemName: "sidebar.right") }
                .buttonStyle(IconButtonStyle())
                .keyboardShortcut("i", modifiers: [.option, .command])
                .help(state.showsInspector ? "Hide inspector (⌥⌘I)" : "Show inspector (⌥⌘I)")
                .padding(.leading, 4)
        }
    }

    private var busyText: String {
        guard let count = state.appCount, count > 0 else { return String(localized: "Analyzing apps…") }
        return String(localized: "Analyzing \(count) apps…")
    }
}

/// `.spin`: 13 pt ring with an accent arc, turning.
struct InsightsSpinner: View {
    var size: CGFloat = 13
    @State private var isTurning = false

    var body: some View {
        ZStack {
            Circle().stroke(Theme.Palette.track, lineWidth: 1.75)
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(Theme.Palette.brand, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                .rotationEffect(.degrees(isTurning ? 360 : 0))
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { isTurning = true }
        }
        .accessibilityHidden(true)
    }
}
