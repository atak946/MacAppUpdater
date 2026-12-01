import AppKit
import MonitorCore
import SwiftUI

// Small building blocks of the Processes page (docs/ideas/ui-redesign/pages/processes.html).
// Each one names the demo CSS class it reproduces.

/// Page-only colors from the demo's `:root` block.
enum ProcessPalette {
    /// `--amber-soft`: fill of the Critical tag and pill.
    static let amberSoft = Theme.Palette.dynamic(light: (0xA85B00, 0.06), dark: (0xF2A03D, 0.1))
    /// `--dim`: veil behind the alert dialogs.
    static let dim = Theme.Palette.dynamic(light: (0x000000, 0.18), dark: (0x000000, 0.35))
}

/// `.prow img` / `.glyph`: the app icon, or a monochrome glyph on a sunken rounded square.
struct ProcessAppIcon: View {
    let image: NSImage?
    let kind: ProcessKind
    let size: CGFloat

    var body: some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            let shape = RoundedRectangle(cornerRadius: size >= 48 ? 13 : size * 0.25, style: .continuous)
            Image(systemName: symbol)
                .font(.system(size: size * (size >= 48 ? 0.43 : 0.54), weight: .regular))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: size, height: size)
                .background(shape.fill(Theme.Palette.sunken))
                .overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
                .accessibilityHidden(true)
        }
    }

    private var symbol: String {
        switch kind {
        case .critical: "lock"
        case .system: "gearshape"
        case .user: "terminal"
        }
    }
}

/// `.kind`: the 16 pt "Critical" / "System" tag in front of a row's subtitle; nothing for user processes.
struct ProcessKindTag: View {
    let kind: ProcessKind

    var body: some View {
        switch kind {
        case .user:
            EmptyView()
        case .system:
            tag(String(localized: "System"), symbol: nil, tint: Theme.Palette.textSecondary, fill: Theme.Palette.sunken)
        case .critical:
            tag(String(localized: "Critical"), symbol: "lock", tint: Theme.Palette.warning, fill: ProcessPalette.amberSoft)
                .help(ProcessCopy.protected)
        }
    }

    private func tag(_ title: String, symbol: String?, tint: Color, fill: Color) -> some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).font(.system(size: 8.5, weight: .semibold)) }
            Text(title)
        }
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 5)
        .frame(height: 16)
        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(fill))
        .fixedSize()
    }
}

/// `.pill`: 20 pt capsule under the inspector title (kind, user, Ended).
struct ProcessPill: View {
    enum Style { case neutral, amber, red }

    let title: String
    let symbol: String
    var style: Style = .neutral

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold))
            Text(title)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(Capsule().fill(fill))
        .overlay {
            if style == .red { Capsule().strokeBorder(Theme.Palette.dangerLine, lineWidth: 0.5) }
        }
        .fixedSize()
    }

    private var tint: Color {
        switch style {
        case .neutral: Theme.Palette.textSecondary
        case .amber: Theme.Palette.warning
        case .red: Theme.Palette.danger
        }
    }

    private var fill: Color {
        switch style {
        case .neutral: Theme.Palette.sunken
        case .amber: ProcessPalette.amberSoft
        case .red: Theme.Palette.dangerFill
        }
    }
}

/// `.ico-btn`: borderless icon button (26 × 24 in rows, 22 × 20 in member rows, 28 × 28 in the footer).
/// `isDanger` turns the glyph red on hover (`.ico-btn.danger`).
struct ProcessIconButtonStyle: ButtonStyle {
    var width: CGFloat = 26
    var height: CGFloat = 24
    var symbolSize: CGFloat = 15
    var isDanger = false

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, style: self)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let style: ProcessIconButtonStyle
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: style.symbolSize * 0.87, weight: .regular))
                .foregroundStyle(foreground)
                .frame(width: style.width, height: style.height)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(fill))
                .opacity(isEnabled ? 1 : 0.3)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }

        private var foreground: Color {
            guard isEnabled, isHovered || configuration.isPressed else { return Theme.Palette.textSecondary }
            return style.isDanger ? Theme.Palette.danger : Theme.Palette.textPrimary
        }

        private var fill: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed { return Theme.Palette.pressedFill }
            return isHovered ? Theme.Palette.hoverFill : .clear
        }
    }
}

/// `.ports`: ":5173" chips; two fit, a third and more collapse into "+n" after the first.
struct ProcessPortChips: View {
    let ports: [UInt16]

    var body: some View {
        let shown = Array(ports.prefix(ports.count > 2 ? 1 : 2))
        HStack(spacing: 3) {
            ForEach(shown, id: \.self) { port in
                chip(":\(port)", isMore: false)
            }
            if ports.count > shown.count {
                chip("+\(ports.count - shown.count)", isMore: true)
            }
        }
        .help(ports.map { ":\($0)" }.joined(separator: "  "))
    }

    private func chip(_ text: String, isMore: Bool) -> some View {
        Text(verbatim: text)
            .font(isMore ? .system(size: 11, weight: .medium) : .system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(isMore ? Theme.Palette.textSecondary : Theme.Palette.textPrimary)
            .padding(.horizontal, 5)
            .frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.sunken))
            .fixedSize()
    }
}

/// Wrapping row layout (`flex-wrap`) for the inspector's port chips and the filter bar.
struct ProcessFlowLayout: Layout {
    var spacing: CGFloat = 5
    var lineSpacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

/// Copy shared by the rows, inspector, menus and dialogs.
enum ProcessCopy {
    static var protected: String { String(localized: "Protected by macOS: quitting it would destabilize your Mac.") }
}
