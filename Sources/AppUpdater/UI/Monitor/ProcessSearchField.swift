import AppKit
import SwiftUI

/// Inline glass search field of the Processes page. While the page is on screen ⌘F focuses this
/// field instead of the top bar search (see `GlassSearchField`).
struct ProcessSearchField: View {
    @Binding var text: String

    var body: some View {
        GlassSearchField(prompt: String(localized: "Search processes, PID or port"), text: $text)
    }
}

/// Glass search field used by the top bar and the Processes page. While it is on screen ⌘F
/// focuses it: a local key monitor consumes the event before menu and `.keyboardShortcut`
/// handling, and is removed again when the field leaves the screen.
struct GlassSearchField: View {
    /// Already localized.
    let prompt: String
    @Binding var text: String
    /// Demo `.search` is 200 pt; Applications, Coverage and History widen it to 220.
    var width: CGFloat = 200

    @FocusState private var isFocused: Bool
    @State private var shortcut = CommandFShortcut()

    /// Demo `.search`: 200 × 28, sunken, magnifier, placeholder and a ⌘F key cap.
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(Theme.Palette.textTertiary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Theme.Palette.textPrimary)
                .focused($isFocused)
                .onExitCommand { isFocused = false }
            if text.isEmpty {
                Kbd(keys: "⌘F").opacity(isFocused ? 0 : 1).accessibilityHidden(true)
            } else {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Palette.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(width: width, height: 28)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.sunken))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Theme.Palette.focusRing, lineWidth: 3)
                .padding(-2)
                .opacity(isFocused ? 1 : 0)
        )
        .padding(.trailing, 4)
        .onAppear { shortcut.install { isFocused = true } }
        .onDisappear { shortcut.remove() }
    }
}

/// Owns an `NSEvent` local monitor that turns ⌘F in the main window into `action`.
@MainActor
final class CommandFShortcut {
    private var monitor: Any?

    func install(_ action: @escaping @MainActor () -> Void) {
        remove()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard Self.isCommandF(event), event.window?.isMainWindow == true, event.window?.attachedSheet == nil else {
                return event
            }
            MainActor.assumeIsolated { action() }
            return nil
        }
    }

    func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private nonisolated static func isCommandF(_ event: NSEvent) -> Bool {
        event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
            && event.charactersIgnoringModifiers?.lowercased() == "f"
    }
}
