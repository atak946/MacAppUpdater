import SwiftUI

/// Demo `.btn` metrics: 28 pt regular, 24 pt small (`.btn.sm`), 32 pt large.
private struct ButtonMetrics {
    let height: CGFloat
    let horizontal: CGFloat
    let font: CGFloat

    init(_ size: ControlSize) {
        switch size {
        case .mini, .small: (height, horizontal, font) = (24, 10, 12)
        case .large, .extraLarge: (height, horizontal, font) = (32, 16, 13.5)
        default: (height, horizontal, font) = (28, 12, 13)
        }
    }
}

private let buttonShape = RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous)

/// Accent button for the one primary action on a screen (`.btn.primary`).
struct PrimaryButtonStyle: ButtonStyle {
    /// Nil uses the accent.
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, tint: tint)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color?
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize

        var body: some View {
            let metrics = ButtonMetrics(controlSize)
            configuration.label
                .font(.system(size: metrics.font, weight: .medium))
                .foregroundStyle(Theme.Palette.onAccent)
                .padding(.horizontal, metrics.horizontal)
                .frame(height: metrics.height)
                .background(buttonShape.fill(fill))
                .overlay(buttonShape.fill(Color.black.opacity(configuration.isPressed ? 0.1 : 0)))
                .overlay(buttonShape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5).mask(alignment: .top) {
                    Rectangle().frame(height: 1)
                })
                .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovered = $0 }
                .contentShape(buttonShape)
        }

        private var fill: Color {
            if let tint { return isHovered && isEnabled ? tint.opacity(0.9) : tint }
            return isHovered && isEnabled ? Theme.Palette.brandHover : Theme.Palette.brand
        }
    }
}

/// Bordered button for secondary actions (`.btn`).
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.Palette.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, tint: tint)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize

        var body: some View {
            let metrics = ButtonMetrics(controlSize)
            configuration.label
                .font(.system(size: metrics.font, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, metrics.horizontal)
                .frame(height: metrics.height)
                .background(buttonShape.fill(isHovered && isEnabled ? Theme.Palette.sunken : Theme.Palette.control))
                .overlay(buttonShape.strokeBorder(Theme.Palette.controlLine, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.08), radius: 0.5, y: 0.5)
                .offset(y: configuration.isPressed ? 0.5 : 0)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovered = $0 }
                .contentShape(buttonShape)
        }
    }
}

/// Borderless text button (`.btn.plain`): secondary label, hover fill.
struct PlainTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize

        var body: some View {
            let metrics = ButtonMetrics(controlSize)
            configuration.label
                .font(.system(size: metrics.font, weight: .medium))
                .foregroundStyle(isHovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .padding(.horizontal, metrics.horizontal)
                .frame(height: metrics.height)
                .background(buttonShape.fill(isHovered && isEnabled ? Theme.Palette.hoverFill : Color.clear))
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovered = $0 }
                .contentShape(buttonShape)
        }
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static func primary(tint: Color) -> PrimaryButtonStyle { PrimaryButtonStyle(tint: tint) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
    static func secondary(tint: Color) -> SecondaryButtonStyle { SecondaryButtonStyle(tint: tint) }
}

extension ButtonStyle where Self == PlainTextButtonStyle {
    static var plainText: PlainTextButtonStyle { PlainTextButtonStyle() }
}
