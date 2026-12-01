import SwiftUI

/// Overview-only tokens from the Premium Mac demo (docs/ideas/ui-redesign/3-premium-mac.html) — values come from the
/// shared palette, so they follow the system appearance.
enum OverviewStyle {
    static let card = Theme.Palette.card
    static let sunken = Theme.Palette.sunken
    static let separator = Theme.Palette.hairline
    static let separatorStrong = Theme.Palette.hairlineStrong
    static let track = Theme.Palette.track
    static let label3 = Theme.Palette.textTertiary
    static let hover = Theme.Palette.hoverFill
    static let criticalFill = Theme.Palette.dangerFill
    /// Neutral ramp for storage segments, strongest first.
    static let ramp = Array(Theme.Palette.ramp.prefix(6))

    static let pageInset: CGFloat = 28
    static let sectionGap: CGFloat = 24
    static let columnGap: CGFloat = 16
    static let cardRadius: CGFloat = 10

}

// MARK: - Card

private struct OverviewCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: OverviewStyle.cardRadius, style: .continuous)
        content
            .background(shape.fill(OverviewStyle.card))
            .clipShape(shape)
            .overlay(shape.strokeBorder(OverviewStyle.separatorStrong, lineWidth: 0.5).allowsHitTesting(false))
    }
}

extension View {
    /// Flat card with a 0.5 pt border and no shadow, as in the demo's `.card`.
    func overviewCard() -> some View { modifier(OverviewCardModifier()) }
}

// MARK: - Section header

/// "Needs you  5 ……… Most urgent first": 13 pt title, optional count and a trailing accessory.
struct OverviewSectionHeader<Trailing: View>: View {
    let title: String
    var count: Int?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            if let count, count > 0 {
                Text(verbatim: "\(count)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(OverviewStyle.label3)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 8)
    }
}

extension OverviewSectionHeader where Trailing == EmptyView {
    init(title: String, count: Int? = nil) {
        self.init(title: title, count: count) { EmptyView() }
    }
}

/// Quiet trailing note of a section header.
struct OverviewMetaText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(OverviewStyle.label3)
            .lineLimit(1)
    }
}

/// Accent text link with a small chevron ("Disk Usage ›").
struct OverviewLink: View {
    let title: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(title)
                Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .semibold))
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.Palette.brand.opacity(isHovered ? 0.85 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Glyph

/// Symbol in a sunken rounded well, standing in for an app icon.
struct OverviewGlyph: View {
    let symbol: String
    var size: CGFloat = 32

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .regular))
            .foregroundStyle(Theme.Palette.textSecondary)
            .frame(width: size, height: size)
            .background(shape.fill(OverviewStyle.sunken))
            .overlay(shape.strokeBorder(OverviewStyle.separator, lineWidth: 0.5))
    }
}

/// App icon at a fixed size.
struct OverviewAppIcon: View {
    let image: NSImage
    var size: CGFloat = 32

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

// MARK: - Sparkline

/// Polyline of recent samples, scaled to `maximum` (or the series' own peak).
struct Sparkline: View {
    let values: [Double]
    var maximum: Double?
    var showsBaseline = false

    var body: some View {
        Canvas { context, size in
            if showsBaseline {
                var base = Path()
                base.move(to: CGPoint(x: 0, y: size.height - 0.5))
                base.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
                context.stroke(base, with: .color(OverviewStyle.separator), lineWidth: 1)
            }
            context.stroke(
                path(in: size), with: .color(Theme.Palette.textSecondary),
                style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
            )
        }
    }

    private func path(in size: CGSize) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let top = max(maximum ?? (values.max() ?? 1), .ulpOfOne)
        let step = size.width / CGFloat(values.count - 1)
        for (index, value) in values.enumerated() {
            let clamped = min(max(value, 0), top) / top
            let point = CGPoint(x: CGFloat(index) * step, y: size.height - 1 - CGFloat(clamped) * (size.height - 2))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

// MARK: - Segmented bar

/// One coloured share of a capacity bar.
struct OverviewSegment: Identifiable {
    let id: String
    let title: String
    let bytes: Int64
    let color: Color
    var isHighlighted = false
}

/// Capacity bar: segments laid end to end over the track, separated by 1.5 pt gaps.
struct SegmentedCapacityBar: View {
    let segments: [OverviewSegment]
    let total: Int64
    var height: CGFloat = 10
    var radius: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 1.5) {
                ForEach(segments) { segment in
                    Rectangle()
                        .fill(segment.color)
                        .frame(width: width(of: segment, in: proxy.size.width))
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: height)
        .background(OverviewStyle.track)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private func width(of segment: OverviewSegment, in available: CGFloat) -> CGFloat {
        guard total > 0 else { return 0 }
        return max(0, available * CGFloat(Double(segment.bytes) / Double(total)))
    }
}

// MARK: - Toggle

/// Compact Mac switch (26 × 15) from the demo's Startup card.
struct OverviewToggle: View {
    let isOn: Bool
    var isLocked = false
    let onChange: (Bool) -> Void

    var body: some View {
        Button { onChange(!isOn) } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.Palette.brand : Theme.Palette.track)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.3), radius: 0.75, y: 0.5)
                    .padding(1.5)
            }
            .frame(width: 26, height: 15)
            .animation(Theme.Motion.press, value: isOn)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
        .opacity(isLocked ? 0.4 : 1)
        .accessibilityLabel(Text("Enabled"))
        .accessibilityValue(Text(isOn ? LocalizedStringKey("On") : LocalizedStringKey("Off")))
    }
}

/// Byte formatting shared by the Overview cards ("158 GB").
enum OverviewFormat {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, value), countStyle: .file)
    }

    /// "Today, 08:02", "Yesterday", "Nov 28".
    static func day(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            let time = date.formatted(date: .omitted, time: .shortened)
            return String(localized: "Today, \(time)")
        }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}
