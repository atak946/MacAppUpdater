import SwiftUI

/// `.fbar`: category capsule and the narrowing chips; the chips wrap under the capsule when the
/// list is too narrow for one line (`flex-wrap`, gap 10).
struct ProcessFilterBar: View {
    @Binding var filter: ProcessFilter
    let chips: Set<ProcessChip>
    let counts: [ProcessFilter: Int]
    let onToggleChip: (ProcessChip) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                capsule
                chipRow
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 10) {
                capsule
                chipRow
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var capsule: some View {
        MonitorFilterCapsule(selection: $filter) { counts[$0] ?? 0 }
    }

    private var chipRow: some View {
        HStack(spacing: 6) {
            ForEach(ProcessChip.allCases) { chip in
                FilterChip(chip: chip, isOn: chips.contains(chip)) { onToggleChip(chip) }
            }
        }
        .fixedSize()
    }
}

/// Window toolbar of the Processes page (demo `.toolbar`): search, "Quit selected" and the inspector
/// toggle. Reads the model live, since the toolbar slot keeps the view it was given.
struct ProcessToolbarItems: View {
    let model: MonitorModel
    @Binding var search: String
    @Binding var showsInspector: Bool
    let onQuitSelected: () -> Void

    var body: some View {
        GlassSearchField(prompt: String(localized: "Name, PID or :port"), text: $search)
        Button(action: onQuitSelected) { Image(systemName: "xmark.circle") }
            .buttonStyle(IconButtonStyle())
            .disabled(!canQuitSelected)
            .help(String(localized: "Quit selected"))
        Button { showsInspector.toggle() } label: {
            Image(systemName: "sidebar.right")
                .foregroundStyle(showsInspector ? Theme.Palette.brand : Theme.Palette.textSecondary)
        }
        .buttonStyle(IconButtonStyle())
        .keyboardShortcut("i", modifiers: [.option, .command])
        .help(showsInspector ? String(localized: "Hide inspector (⌥⌘I)") : String(localized: "Show inspector (⌥⌘I)"))
        .padding(.leading, 4)
    }

    private var canQuitSelected: Bool {
        guard let selection = model.selection, selection.isRunning else { return false }
        return model.canTerminate(selection.item.group)
    }
}

/// `.chip`: 24 pt toggle with a hairline outline; on, an accent-soft fill, accent ring and a check.
private struct FilterChip: View {
    let chip: ProcessChip
    let isOn: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: isOn ? "checkmark" : chip.symbol)
                    .font(.system(size: 10, weight: isOn ? .bold : .medium))
                    .foregroundStyle(isOn ? Theme.Palette.brand : Theme.Palette.textTertiary)
                    .frame(width: 12, height: 12)
                Text(chip.title)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isOn || isHovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            .padding(.leading, 8)
            .padding(.trailing, 9)
            .frame(height: 24)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(isOn ? Theme.Palette.focusRing : Theme.Palette.hairlineStrong, lineWidth: 0.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 6, style: .continuous) }

    private var fill: Color {
        if isOn { return Theme.Palette.selectionFill }
        return isHovered ? Theme.Palette.hoverFill : Color.clear
    }
}
