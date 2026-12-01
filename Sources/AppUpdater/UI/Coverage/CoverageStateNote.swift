import AppKit
import SwiftUI

// Small pieces of the Coverage / Excluded demo (docs/ideas/ui-redesign/pages/coverage.html).

/// `.note`: tinted explanation band across the top of a card, with an optional trailing button.
struct CoverageStateNote<Trailing: View>: View {
    let symbol: String
    let tint: Color
    let meaning: String
    let remedy: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 20, height: 20)
                .overlay(Circle().strokeBorder(tint, lineWidth: 1.25))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(meaning)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(remedy)
                    .font(.system(size: 11.5))
                    .lineSpacing(2)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(EdgeInsets(top: 11, leading: 16, bottom: 12, trailing: 14))
        .background(tint.opacity(0.06))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .accessibilityElement(children: .contain)
    }
}

extension CoverageStateNote where Trailing == EmptyView {
    init(symbol: String, tint: Color, meaning: String, remedy: String) {
        self.init(symbol: symbol, tint: tint, meaning: meaning, remedy: remedy) { EmptyView() }
    }
}

/// `.ov-sec-h`: "Title  3  · hint" with optional trailing meta.
struct CoverageSectionHead: View {
    let title: String
    var count: Int?
    var hint: String?
    var meta: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            if let count {
                Text("\(count)").font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            if let hint {
                Text(verbatim: "· \(hint)").font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let meta {
                Text(meta).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
            }
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 8)
        .accessibilityElement(children: .combine)
    }
}

/// `.ov-sec`: section head over a `.card`, 28 pt page margins, 24 pt below.
struct CoverageSection<Content: View>: View {
    let head: CoverageSectionHead?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let head { head }
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .demoCard()
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }
}

/// `.empty`: icon tile, title, message and an optional button.
struct CoverageEmptyState<Action: View>: View {
    let symbol: String
    var tint: Color = Theme.Palette.textSecondary
    let title: String
    let message: String
    var padding = EdgeInsets(top: 56, leading: 24, bottom: 60, trailing: 24)
    @ViewBuilder var action: Action

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.Palette.sunken))
                .padding(.bottom, 6)
            Text(title).font(.system(size: 15, weight: .semibold)).tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
                .fixedSize(horizontal: false, vertical: true)
            action.padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(padding)
    }
}

extension CoverageEmptyState where Action == EmptyView {
    init(symbol: String, tint: Color = Theme.Palette.textSecondary, title: String, message: String,
         padding: EdgeInsets = EdgeInsets(top: 56, leading: 24, bottom: 60, trailing: 24)) {
        self.init(symbol: symbol, tint: tint, title: title, message: message, padding: padding) { EmptyView() }
    }
}

/// `.skel.shimmer`: placeholder row while the first check runs.
struct CoverageSkeletonRow: View {
    @State private var isDim = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 6) {
                Capsule().frame(height: 10)
                GeometryReader { proxy in Capsule().frame(width: proxy.size.width * 0.4, height: 8) }
                    .frame(height: 8)
            }
            Capsule().frame(width: 80, height: 10)
        }
        .foregroundStyle(Theme.Palette.sunken)
        .padding(.horizontal, 16)
        .frame(height: 56)
        .opacity(isDim ? 0.55 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { isDim = true }
        }
        .accessibilityHidden(true)
    }
}

/// `.ico-btn`: 26 × 24 icon button revealed on row hover; the title is tooltip and accessibility label.
struct CoverageIconAction: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(isHovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isHovered ? Theme.Palette.hoverFill : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// App icon, or the dashed placeholder for an app that is no longer installed (`.glyph.dashed`).
struct CoverageAppIcon: View {
    let image: NSImage?
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: size * 0.8, weight: .ultraLight))
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// `.seg`: segmented control with optional quiet counts (toolbar tabs, filter bar).
struct CoverageSegmented<Option: Hashable>: View {
    struct Item {
        let option: Option
        let title: String
        var count: Int?
        var shortcut: KeyEquivalent?
    }

    let items: [Item]
    let selection: Option
    var height: CGFloat = 22
    var horizontalPadding: CGFloat = 10
    let onSelect: (Option) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.option) { item in
                button(item)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.track))
    }

    @ViewBuilder
    private func button(_ item: Item) -> some View {
        let base = Button { onSelect(item.option) } label: { label(item) }.buttonStyle(.plain)
        if let shortcut = item.shortcut {
            base.keyboardShortcut(shortcut, modifiers: .command)
        } else {
            base
        }
    }

    private func label(_ item: Item) -> some View {
        let isOn = item.option == selection
        return HStack(spacing: 5) {
            Text(item.title).foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            if let count = item.count {
                Text("\(count)")
                    .fontWeight(.medium)
                    .foregroundStyle(isOn ? Theme.Palette.textSecondary : Theme.Palette.textTertiary)
            }
        }
        .font(.system(size: 12).monospacedDigit())
        .padding(.horizontal, horizontalPadding)
        .frame(height: height)
        .background {
            if isOn {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Theme.Palette.control)
                    .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
            }
        }
        .contentShape(Rectangle())
    }
}

/// `.link` with a trailing chevron ("Include them again from Excluded ›").
struct CoverageChevronLink: View {
    let title: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 1) {
                Text(title)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12))
            .foregroundStyle(isHovered ? Theme.Palette.brandHover : Theme.Palette.brand)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
