import MaintenanceCore
import SwiftUI

/// Demo `.drow`: checkbox · line icon · name (+ Partial tag) · share bar · size · files, with
/// Reveal and Move to Trash fading in on hover.
struct DiskUsageRow: View {
    let node: DiskUsageNode
    /// 0...1 of the parent folder's size.
    let share: Double
    /// The folder is being measured again; the size slot shows a spinner.
    var isRescanning = false
    /// The row is checked for a batch action.
    var isSelected = false
    /// Hovered here or on its sunburst segment (`.drow.hot`).
    var isHighlighted = false
    let onToggle: () -> Void
    let onOpen: () -> Void
    var onReveal: () -> Void = {}
    var onTrash: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }

    private var canOpen: Bool { DiskUsageStyle.canOpen(node) }
    private var isSmallFiles: Bool { node.kind == .smallFiles }

    var body: some View {
        HStack(spacing: DiskUsageStyle.columnGap) {
            checkbox
            iconView
            nameColumn.frame(maxWidth: .infinity, alignment: .leading)
            shareColumn.frame(width: DiskUsageStyle.shareWidth)
            sizeLabel.frame(width: DiskUsageStyle.sizeWidth, alignment: .trailing)
            Text(node.kind == .file ? "—" : node.fileCount.formatted())
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textTertiary)
                .lineLimit(1)
                .frame(width: DiskUsageStyle.filesWidth, alignment: .trailing)
            quickActions.frame(width: DiskUsageStyle.actionsWidth, alignment: .trailing)
        }
        .padding(.leading, DiskUsageStyle.rowLeading)
        .padding(.trailing, DiskUsageStyle.rowTrailing)
        .frame(height: DiskUsageStyle.rowHeight)
        .background(rowFill)
        .overlay(alignment: .bottom) { DemoRowSeparator(leading: DiskUsageStyle.dividerInset) }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .onHover(perform: onHover)
        .animation(.easeOut(duration: 0.1), value: isHighlighted)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text("Reveal in Finder"), onReveal)
        .accessibilityAction(named: Text("Move to Trash…"), onTrash)
        .accessibilityHint(canOpen ? Text("Opens the folder") : Text(""))
    }

    private var rowFill: Color {
        if isSelected { return Theme.Palette.selectionFill }
        return isHighlighted ? Theme.Palette.hoverFill : .clear
    }

    /// `.ico-btn` pair: hidden until the row is hovered.
    @ViewBuilder
    private var quickActions: some View {
        if !isSmallFiles {
            HStack(spacing: 0) {
                Button(action: onReveal) { Image(systemName: "arrow.up.forward.square") }
                    .buttonStyle(DiskUsageIconButtonStyle())
                    .help(String(localized: "Reveal in Finder"))
                Button(action: onTrash) { Image(systemName: "trash") }
                    .buttonStyle(DiskUsageIconButtonStyle(isDanger: true))
                    .help(String(localized: "Move to Trash…"))
            }
            .opacity(isHighlighted ? 1 : 0)
            .allowsHitTesting(isHighlighted)
        }
    }

    /// The folded "smaller files" row cannot be trashed, so it keeps an empty slot instead.
    @ViewBuilder
    private var checkbox: some View {
        if isSmallFiles {
            Color.clear.frame(width: DiskUsageStyle.checkbox, height: DiskUsageStyle.checkbox)
        } else {
            CleanupCheckbox(state: isSelected ? .all : .none, action: onToggle)
                .help(String(localized: "Select for Move to Trash"))
        }
    }

    /// `.fi`: line icon in the secondary label color, the accent once checked.
    private var iconView: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .light))
            .foregroundStyle(isSelected ? DiskUsageStyle.tint : Theme.Palette.textSecondary)
            .frame(width: DiskUsageStyle.icon, height: DiskUsageStyle.icon)
    }

    private var symbol: String {
        switch node.kind {
        case .folder: "folder"
        case .file: "doc"
        case .smallFiles: "doc.on.doc"
        }
    }

    private var nameColumn: some View {
        HStack(spacing: 6) {
            Text(DiskUsageStyle.displayName(node))
                .font(.system(size: 13))
                .foregroundStyle(isSmallFiles ? Theme.Palette.textSecondary : Theme.Palette.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            if node.isPartial {
                Text("Partial")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .padding(.horizontal, 5)
                    .frame(height: 16)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.sunken))
                    .fixedSize()
                    .help(String(localized: "Some folders inside could not be read, so the real size may be larger."))
            }
        }
    }

    /// `.share`: bar (accent when checked) and the percentage in a 32 pt slot.
    private var shareColumn: some View {
        HStack(spacing: 8) {
            DiskUsageMeter(share: share, tint: isSelected ? DiskUsageStyle.tint : Theme.Palette.textTertiary)
            Text(DiskUsageStyle.percent(share))
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 32, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var sizeLabel: some View {
        if isRescanning {
            ProgressView().controlSize(.small)
        } else {
            Text(DiskUsageStyle.bytes(node.sizeInBytes))
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .contentTransition(.numericText())
        }
    }
}

/// `.ico-btn`: 26 × 24 borderless icon button; the danger variant turns red on hover.
struct DiskUsageIconButtonStyle: ButtonStyle {
    var isDanger = false

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, isDanger: isDanger)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let isDanger: Bool
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 13))
                .foregroundStyle(foreground)
                .frame(width: 26, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isHovered || configuration.isPressed ? Theme.Palette.hoverFill : .clear)
                )
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }

        private var foreground: Color {
            guard isHovered else { return Theme.Palette.textSecondary }
            return isDanger ? Theme.Palette.danger : Theme.Palette.textPrimary
        }
    }
}
