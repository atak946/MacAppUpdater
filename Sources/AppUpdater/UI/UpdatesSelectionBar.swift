import SwiftUI

/// Demo `.selbar` on Updates: "6 selected · 419 MB", Update ⌘U, Skip Version, Clear esc.
struct UpdatesSelectionBar: View {
    let count: Int
    let size: String?
    let isBusy: Bool
    /// Skip Version only applies to apps; checked command-line tools alone can't be skipped.
    var canSkip = true
    let onUpdate: () -> Void
    let onSkip: () -> Void
    let onClear: () -> Void

    var body: some View {
        FloatingSelectionBar(count: count, detail: size) {
            Button(action: onUpdate) { SelectionBarLabel(title: String(localized: "Update"), keys: "⌘U", isOnAccent: true) }
                .buttonStyle(.primary)
                .controlSize(.small)
                .disabled(isBusy)
                .keyboardShortcut("u", modifiers: .command)
                .help(String(localized: "Update the checked apps (⌘U)"))
            Button(String(localized: "Skip Version"), action: onSkip)
                .buttonStyle(SelectionBarButtonStyle())
                .disabled(isBusy || !canSkip)
                .help(String(localized: "Hide these versions; the next release shows up again"))
            SelectionBarDivider()
            Button(action: onClear) { SelectionBarLabel(title: String(localized: "Clear"), keys: "esc") }
                .buttonStyle(SelectionBarButtonStyle())
                .keyboardShortcut(.cancelAction)
                .help(String(localized: "Clear selection"))
        }
    }
}
