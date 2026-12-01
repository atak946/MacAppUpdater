import SwiftUI

/// SF Symbol in the tint over a quiet graphite well; no gradients, no halo.
struct IconTile: View {
    let symbol: String
    var tint: Color = Theme.Palette.brand
    var size: CGFloat = 20
    var glows = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(shape.fill(tint.opacity(0.13)))
            .overlay(shape.strokeBorder(tint.opacity(0.18), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

/// Eyebrow + title opening a page section, with optional trailing content.
struct SectionHeader<Trailing: View>: View {
    let eyebrow: String?
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                if let eyebrow {
                    Text(eyebrow.uppercased())
                        .font(Theme.Typography.eyebrow)
                        .tracking(1.4)
                        .foregroundStyle(Theme.Palette.textTertiary)
                }
                Text(title)
                    .font(Theme.Typography.sectionTitle)
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            Spacer(minLength: Theme.Spacing.m)
            trailing
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(eyebrow: String? = nil, title: String) {
        self.init(eyebrow: eyebrow, title: title) { EmptyView() }
    }
}

/// Large page title with subtitle and trailing actions.
struct PageHeader<Actions: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.Spacing.l) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(title)
                    .font(Theme.Typography.display)
                    .tracking(Theme.Typography.displayTracking)
                    .foregroundStyle(Theme.textGradient)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .contentTransition(.opacity)
                }
            }
            Spacer(minLength: Theme.Spacing.l)
            actions
        }
        .padding(.bottom, Theme.Spacing.xs)
    }
}

/// Glass stat card: glowing icon tile, big gradient numeral and a label.
struct StatTile: View {
    let value: String
    let label: String
    let symbol: String
    var tint: Color = Theme.Palette.brand
    var action: (() -> Void)?

    @State private var isHovered = false

    var body: some View {
        Group {
            if let action {
                Button(action: action) { content }
                    .buttonStyle(.plain)
                    .onHover { isHovered = $0 }
            } else {
                content
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            HStack {
                IconTile(symbol: symbol, tint: tint, size: 30, glows: isHovered)
                Spacer()
                if action != nil {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .opacity(isHovered ? 1 : 0)
                        .offset(x: isHovered ? 0 : -4, y: isHovered ? 0 : 4)
                }
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(value)
                    .font(Theme.Typography.numeral(32))
                    .foregroundStyle(Theme.textGradient)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text(label)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(Theme.Spacing.l + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(.raised)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                .fill(isHovered ? Theme.Palette.hoverFill : Color.clear)
                .allowsHitTesting(false)
        )
        .animation(Theme.Motion.hover, value: isHovered)
        .contentShape(Rectangle())
    }
}

/// Circular progress ring with a glowing gradient stroke and a centered label.
/// Live gauge: no glow and no animation, since a blurred or interpolated ring is
/// re-rendered on the CPU every time the value changes.
struct ProgressRing<Label: View>: View {
    /// 0...1
    let value: Double
    var tint: Color = Theme.Palette.brand
    var lineWidth: CGFloat = 10
    @ViewBuilder var label: Label

    var body: some View {
        ZStack {
            Circle().stroke(Theme.Palette.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(value, 1)))
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            label
        }
    }
}

/// Hero orb: glowing glass sphere with a gradient ring that spins while `isActive`.
struct ScanOrb<Content: View>: View {
    var tint: Color = Theme.Palette.brand
    var isActive = false
    var diameter: CGFloat = 200
    /// 0...1 fill of the ring when idle (e.g. a health score).
    var progress: Double = 1
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotation: Double = 0
    @State private var breathe = false

    var body: some View {
        ZStack {
            // Track + ring.
            Circle()
                .stroke(Theme.Palette.track, lineWidth: ringWidth)
                .frame(width: diameter, height: diameter)
            Circle()
                .trim(from: 0, to: isActive ? 0.72 : max(0.001, min(progress, 1)))
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                )
                .frame(width: diameter, height: diameter)
                .rotationEffect(.degrees(-90 + rotation))
                .glow(tint, radius: 12, opacity: 0.8)
            // Glass core.
            Circle()
                .fill(Theme.Palette.surface)
                .overlay(Circle().strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
                .frame(width: diameter - ringWidth * 4, height: diameter - ringWidth * 4)
            content
        }
        .frame(width: diameter * 1.15, height: diameter * 1.15)
        .animation(Theme.Motion.content, value: progress)
        .onAppear(perform: startMotion)
        .onChange(of: isActive) { _, _ in startMotion() }
    }

    private var ringWidth: CGFloat { max(6, diameter * 0.045) }

    private func startMotion() {
        // Idle orbs stay still: endless animations keep the whole window re-rendering.
        guard !reduceMotion, isActive else {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.9)) { rotation = 0; breathe = false }
            return
        }
        withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { breathe = true }
        if isActive {
            rotation = 0
            withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { rotation = 360 }
        } else {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.9)) { rotation = 0 }
        }
    }
}

/// Designed empty / error / loading state for a page or card.
struct EmptyStateView: View {
    /// Nil shows a spinner.
    let symbol: String?
    var tint: Color = Theme.Palette.brand
    let title: String
    var message: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.1))
                    .frame(width: 64, height: 64)
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(tint)
                } else {
                    ProgressView().controlSize(.regular).tint(.white)
                }
            }
            VStack(spacing: Theme.Spacing.s) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textGradient)
                    .multilineTextAlignment(.center)
                if let message {
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.primary)
                    .padding(.top, Theme.Spacing.xs)
            }
        }
        .padding(Theme.Spacing.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Small tinted capsule for status text ("Up to date", "3 warnings").
struct StatusPill: View {
    let title: String
    var symbol: String?
    var tint: Color = Theme.Palette.textSecondary

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            Text(title)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(tint.opacity(0.12)))
        .fixedSize()
    }
}

/// Hairline divider for rows inside glass cards.
struct GlassDivider: View {
    var leadingInset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Theme.Palette.hairline)
            .frame(height: 0.5)
            .padding(.leading, leadingInset)
    }
}
