import MaintenanceCore
import SwiftUI

/// Demo `.selbar` for Disk Usage: "2 selected · 62.9 GB", Reveal ⌘R, Move to Trash ⌘⌫, Clear esc.
/// ⌘⌫ itself is handled by the focused list (see `DiskUsageTable`), so text fields keep it.
struct DiskUsageSelectionBar: View {
    let selected: [DiskUsageNode]
    let isTrashing: Bool
    let onReveal: () -> Void
    let onTrash: () -> Void
    let onClear: () -> Void

    private var totalSize: Int64 { selected.reduce(0) { $0 + $1.sizeInBytes } }

    var body: some View {
        FloatingSelectionBar(count: selected.count, detail: DiskUsageStyle.bytes(totalSize)) {
            Button(action: onReveal) { SelectionBarLabel(title: String(localized: "Reveal"), keys: "⌘R") }
                .buttonStyle(SelectionBarButtonStyle())
                .keyboardShortcut("r", modifiers: .command)
                .help(String(localized: "Reveal in Finder"))
            Button(action: onTrash) { SelectionBarLabel(title: String(localized: "Move to Trash"), keys: "⌘⌫") }
                .buttonStyle(SelectionBarButtonStyle(tint: Theme.Palette.danger))
                .disabled(isTrashing)
            SelectionBarDivider()
            Button(action: onClear) { SelectionBarLabel(title: String(localized: "Clear"), keys: "esc") }
                .buttonStyle(SelectionBarButtonStyle())
                .keyboardShortcut(.cancelAction)
                .help(String(localized: "Clear selection"))
        }
    }
}

// MARK: Shared selection bar kit (Disk Usage and Updates)

/// Demo `.selbar`: glass capsule floating over the list, "N selected · size" then its buttons.
struct FloatingSelectionBar<Actions: View>: View {
    let count: Int
    var detail: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: 2) {
            (Text("\(count) selected").fontWeight(.semibold)
                + Text(detail.map { " · \($0)" } ?? "").foregroundStyle(Theme.Palette.textSecondary))
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(Theme.Palette.textPrimary)
                .contentTransition(.numericText())
                .padding(.trailing, 8)
            actions
        }
        .fixedSize()
        .padding(EdgeInsets(top: 5, leading: 14, bottom: 5, trailing: 5))
        .background(shape.fill(Theme.Palette.glass))
        .background(.ultraThinMaterial, in: shape)
        .overlay(shape.strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5))
        .shadow(color: Theme.Palette.floatingShadow, radius: 18, y: 12)
        .shadow(color: .black.opacity(0.06), radius: 3, y: 2)
    }
}

/// Title followed by its key cap (`.selbar .btn kbd`).
struct SelectionBarLabel: View {
    let title: String
    let keys: String
    var isOnAccent = false

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            ToolbarKeyCap(keys: keys, isOnAccent: isOnAccent)
        }
    }
}

/// `.selbar .div`: 0.5 × 18 pt rule.
struct SelectionBarDivider: View {
    var body: some View {
        Rectangle().fill(Theme.Palette.hairlineStrong).frame(width: 0.5, height: 18).padding(.horizontal, 4)
    }
}

/// `.btn.plain.sm` (and `.danger`): 24 pt borderless text button with a hover fill.
struct SelectionBarButtonStyle: ButtonStyle {
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, tint: tint)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color?
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous)
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint ?? (isHovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(shape.fill(isHovered && isEnabled ? Theme.Palette.hoverFill : Color.clear))
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }
    }
}
