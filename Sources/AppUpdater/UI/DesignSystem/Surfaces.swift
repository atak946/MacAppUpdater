import SwiftUI

/// Elevation of a glass container.
enum SurfaceLevel {
    /// Flush grouping inside another surface.
    case inset
    /// Default glass card on the backdrop.
    case raised
    /// Hero or floating element: stronger edge light and a deeper shadow.
    case elevated
}

private struct SurfaceModifier: ViewModifier {
    let level: SurfaceLevel
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(stroke, lineWidth: 0.5).allowsHitTesting(false))
            .shadow(color: level == .elevated ? Theme.Palette.floatingShadow : .clear, radius: level == .elevated ? 8 : 0, y: 4)
    }

    private var fill: Color {
        switch level {
        case .inset: Theme.Palette.hoverFill
        case .raised: Theme.Palette.surface
        case .elevated: Theme.Palette.sunken
        }
    }

    private var stroke: Color {
        switch level {
        case .inset: Color.clear
        case .raised: Theme.Palette.hairline
        case .elevated: Theme.Palette.floatingLine
        }
    }
}

private struct OnBackdropKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True below `AppBackdrop`, so pages don't paint a second background.
    var isOnBackdrop: Bool {
        get { self[OnBackdropKey.self] }
        set { self[OnBackdropKey.self] = newValue }
    }
}

private struct PageBackgroundModifier: ViewModifier {
    @Environment(\.isOnBackdrop) private var isOnBackdrop

    func body(content: Content) -> some View {
        if isOnBackdrop {
            content.scrollContentBackground(.hidden)
        } else {
            content
                .scrollContentBackground(.hidden)
                .background { AppBackdrop(isAnimated: false).ignoresSafeArea() }
                .environment(\.isOnBackdrop, true)
                .environment(\.colorScheme, .dark)
        }
    }
}

extension View {
    /// Wraps the view in a flat card with a hairline border. Apply padding before calling.
    func surface(_ level: SurfaceLevel = .raised, radius: CGFloat = Theme.Radius.l) -> some View {
        modifier(SurfaceModifier(level: level, radius: radius))
    }

    /// Root of a page: transparent over the app backdrop, or paints its own (sheets, popovers).
    func pageBackground() -> some View {
        modifier(PageBackgroundModifier())
    }

    /// Rounded hover highlight for rows; the caller owns `isHovered`.
    func hoverHighlight(_ isHovered: Bool, radius: CGFloat = Theme.Radius.m) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(isHovered ? Theme.Palette.hoverFill : .clear)
        )
        .animation(Theme.Motion.hover, value: isHovered)
    }

    /// Glows are gone in the Premium Mac direction; kept as a no-op so call sites compile.
    func glow(_ color: Color, radius: CGFloat = 14, opacity: Double = 0.55) -> some View {
        self
    }
}
