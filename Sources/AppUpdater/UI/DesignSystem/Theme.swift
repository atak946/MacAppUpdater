import AppKit
import SwiftUI

/// Design tokens shared by every screen. Direction: "Premium Mac" (docs/ideas/ui-redesign/3-premium-mac.html)
/// — flat neutral graphite surfaces, hairline separators, one blue accent, semantic red/amber/green
/// only where they carry meaning, no gradients or glows. Light and dark follow the system.
enum Theme {
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 48
        /// Outer padding of a scrolling page.
        static let page: CGFloat = 28
        /// Readable content width for list/dashboard pages.
        static let contentWidth: CGFloat = 1600
    }

    enum Radius {
        static let s: CGFloat = 6
        static let m: CGFloat = 8
        static let l: CGFloat = 10
        static let xl: CGFloat = 12
    }

    enum Motion {
        static let hover = Animation.easeOut(duration: 0.18)
        static let press = Animation.spring(response: 0.25, dampingFraction: 0.7)
        static let content = Animation.spring(response: 0.5, dampingFraction: 0.85)
    }

    /// Every color follows the system appearance: light and dark values are the demo's `:root` and
    /// dark-theme blocks (docs/ideas/ui-redesign/3-premium-mac.html).
    enum Palette {
        /// Window content background (`--content`).
        static let canvas = dynamic(light: 0xFFFFFF, dark: 0x1E1E20)
        /// Sidebar tint over the vibrancy material (`--sidebar`).
        static let sidebar = dynamic(light: (0xECECF0, 0.66), dark: (0x2A2A2E, 0.62))
        /// The sidebar's trailing edge (`--sidebar-line`).
        static let sidebarLine = dynamic(light: (0x000000, 0.07), dark: (0x000000, 0.5))
        /// Inspectors (`--inspector`).
        static let surface = dynamic(light: 0xF9F9FA, dark: 0x232326)
        /// Dashboard cards (`--card`).
        static let card = dynamic(light: 0xFFFFFF, dark: 0x242427)
        /// Search fields, glyph wells, keyboard hints (`--sunken`).
        static let sunken = dynamic(light: 0xF2F2F4, dark: 0x2A2A2D)
        /// Bordered controls (`--control`).
        static let control = dynamic(light: 0xFFFFFF, dark: 0x3A3A3D)
        /// Bordered controls' outline (`--control-line`).
        static let controlLine = dynamic(light: (0x000000, 0.14), dark: (0xFFFFFF, 0.08))
        /// Empty part of bars and meters (`--track`).
        static let track = dynamic(light: (0x7F7F87, 0.16), dark: (0x7F7F87, 0.22))

        /// The single accent (`--accent`).
        static let brand = dynamic(light: 0x0A6CDF, dark: 0x3B8CF0)
        static let brandHover = dynamic(light: 0x0860C8, dark: 0x4F98F2)
        /// Kept for older call sites; same accent so nothing turns pink.
        static let brandSecondary = brand
        /// Neutral used for bars and secondary marks.
        static let brandTertiary = dynamic(light: 0x86868B, dark: 0x9C9CA1)
        /// Focus ring (`--accent-ring`).
        static let focusRing = dynamic(light: (0x0A6CDF, 0.45), dark: (0x3B8CF0, 0.55))

        static let success = dynamic(light: 0x1F8A3D, dark: 0x3CCF6A)
        static let warning = dynamic(light: 0xA85B00, dark: 0xF2A03D)
        static let danger = dynamic(light: 0xD4252F, dark: 0xFF5A52)
        static let info = brand
        /// Security callout fill and outline (`--red-soft`, `--red-line`).
        static let dangerFill = dynamic(light: (0xD4252F, 0.045), dark: (0xFF5A52, 0.06))
        static let dangerLine = dynamic(light: (0xD4252F, 0.2), dark: (0xFF5A52, 0.22))

        static let textPrimary = dynamic(light: 0x1D1D1F, dark: 0xF2F2F4)
        static let textSecondary = dynamic(light: 0x6E6E73, dark: 0x98989F)
        static let textTertiary = dynamic(light: 0xA1A1A6, dark: 0x636369)

        /// Separators and card borders (`--sep`).
        static let hairline = dynamic(light: (0x000000, 0.075), dark: (0xFFFFFF, 0.07))
        /// Stronger separators, card outlines, kbd bottoms (`--sep-strong`).
        static let hairlineStrong = dynamic(light: (0x000000, 0.13), dark: (0xFFFFFF, 0.12))
        static let hoverFill = dynamic(light: (0x000000, 0.035), dark: (0xFFFFFF, 0.035))
        static let pressedFill = dynamic(light: (0x000000, 0.07), dark: (0xFFFFFF, 0.08))
        /// Selected rows (`--accent-soft`).
        static let selectionFill = dynamic(light: (0x0A6CDF, 0.075), dark: (0x3B8CF0, 0.12))
        /// Selected sidebar row (`--side-sel`).
        static let sidebarSelection = dynamic(light: (0x000000, 0.075), dark: (0xFFFFFF, 0.09))
        /// Floating panels: popovers, selection bars (`--glass`).
        static let glass = dynamic(light: (0xFCFCFD, 0.78), dark: (0x2C2C30, 0.78))
        /// Shadow under floating panels.
        static let floatingShadow = dynamic(light: (0x000000, 0.16), dark: (0x000000, 0.55))
        /// Outline of floating panels.
        static let floatingLine = dynamic(light: (0x000000, 0.16), dark: (0xFFFFFF, 0.12))
        /// Text and glyphs on the accent.
        static let onAccent = Color.white

        /// Neutral 8-step ramp for disk segments and charts (`--ramp-0…7`), strongest first.
        static let ramp: [Color] = [
            dynamic(light: 0x55555A, dark: 0xD8D8DC), dynamic(light: 0x6E6E73, dark: 0xB9B9BE),
            dynamic(light: 0x86868B, dark: 0x9C9CA1), dynamic(light: 0x9D9DA2, dark: 0x818186),
            dynamic(light: 0xB3B3B8, dark: 0x69696E), dynamic(light: 0xC6C6CB, dark: 0x56565A),
            dynamic(light: 0xD4D4D8, dark: 0x47474B), dynamic(light: 0xDFDFE3, dark: 0x3C3C40),
        ]

        static func dynamic(light: UInt32, dark: UInt32) -> Color {
            dynamic(light: (light, 1), dark: (dark, 1))
        }

        static func dynamic(light: (UInt32, CGFloat), dark: (UInt32, CGFloat)) -> Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                let (value, alpha) = isDark ? dark : light
                return nsColor(value, alpha: alpha)
            })
        }

        private static func nsColor(_ value: UInt32, alpha: CGFloat) -> NSColor {
            NSColor(
                srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: alpha
            )
        }
    }

    enum Typography {
        /// Big page title.
        static let display = Font.system(size: 26, weight: .semibold)
        /// Hero headline on the Overview.
        static let hero = Font.system(size: 30, weight: .semibold)
        static let sectionTitle = Font.system(size: 15, weight: .semibold)
        /// Small caps label above a section title.
        static let eyebrow = Font.system(size: 10.5, weight: .semibold)
        /// Large numerals for stats and counters.
        static func numeral(_ size: CGFloat) -> Font {
            .system(size: size * 0.85, weight: .semibold).monospacedDigit()
        }
        /// Display sizes are set at their natural tracking.
        static let displayTracking: CGFloat = 0
    }

    /// Flat accent; the name stays for older call sites.
    static var brandGradient: LinearGradient {
        LinearGradient(colors: [Palette.brand, Palette.brand], startPoint: .top, endPoint: .bottom)
    }

    /// Solid primary label; the name stays for older call sites.
    static var textGradient: LinearGradient {
        LinearGradient(colors: [Palette.textPrimary, Palette.textPrimary], startPoint: .top, endPoint: .bottom)
    }

    /// Flat tint; the name stays for older call sites.
    static func gradient(for tint: Color) -> LinearGradient {
        LinearGradient(colors: [tint, tint], startPoint: .top, endPoint: .bottom)
    }
}
