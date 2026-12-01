import SwiftUI

/// `.fcap`: category switch of the Processes page — a 2 pt track, 22 pt segments with a quiet count,
/// the selected one raised on the control fill. Each segment explains its category in a tooltip.
struct MonitorFilterCapsule: View {
    @Binding var selection: ProcessFilter
    let count: (ProcessFilter) -> Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ProcessFilter.allCases) { option in
                segment(option)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.track))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Category"))
    }

    private func segment(_ option: ProcessFilter) -> some View {
        let isSelected = selection == option
        return Button {
            selection = option
        } label: {
            HStack(spacing: 5) {
                Text(option.title)
                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                Text("\(count(option))")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(isSelected ? Theme.Palette.textSecondary : Theme.Palette.textTertiary)
            }
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Theme.Palette.control)
                        .shadow(color: .black.opacity(0.1), radius: 1.5, y: 1) // perf-guard: allow (selected segment; changes only on click)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(option.help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
