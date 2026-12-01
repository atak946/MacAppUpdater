import SwiftUI

/// Demo `diffVersion()`: "2.47.0 → 2.47.**1**". The old version and the arrow are tertiary, the part
/// of the new version shared with the old one is secondary, the changed tail is semibold label colour.
/// Used by Command Line Tools and History.
enum VersionChangeText {
    enum Arrow {
        case forward
        /// Rollbacks: "↩".
        case undo
    }

    /// `arrowSpacing` is the demo's `.arrow { margin: 0 4px }` (History uses 5).
    static func text(from old: String, to new: String, arrow: Arrow = .forward, arrowSpacing: CGFloat = 4) -> Text {
        let shared = sharedPrefixLength(old, new)
        let prefix = String(new.prefix(shared))
        let changed = String(new.dropFirst(shared))
        let gap = arrowSpacing >= 5 ? "\u{2004}" : "\u{2005}"
        let symbol = arrow == .undo ? "↩" : "→"
        return Text(verbatim: old).foregroundStyle(Theme.Palette.textTertiary)
            + Text(verbatim: "\(gap)\(symbol)\(gap)").foregroundStyle(Theme.Palette.textTertiary)
            + Text(verbatim: prefix).foregroundStyle(Theme.Palette.textSecondary)
            + Text(verbatim: changed).fontWeight(.semibold).foregroundStyle(Theme.Palette.textPrimary)
    }

    /// Character-level common prefix, exactly like the demo.
    static func sharedPrefixLength(_ old: String, _ new: String) -> Int {
        zip(old, new).prefix { $0 == $1 }.count
    }
}

/// Demo `.spin`: a small ring with one coloured quarter that keeps turning.
struct DemoSpinner: View {
    var size: CGFloat = 11
    var lineWidth: CGFloat = 1.6
    var tint: Color = Theme.Palette.brand
    @State private var isTurning = false

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.25), lineWidth: lineWidth)
            Circle().trim(from: 0, to: 0.25).stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(isTurning ? 360 : 0))
        }
        .frame(width: size, height: size)
        .animation(.linear(duration: 0.8).repeatForever(autoreverses: false), value: isTurning)
        .onAppear { isTurning = true }
        .accessibilityHidden(true)
    }
}
