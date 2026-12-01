import SwiftUI

// Building blocks shared by every page of the Premium Mac demo (docs/ideas/ui-redesign/pages/*.html).
// Each one names the demo CSS class it reproduces.

/// `.page-head`: 26 pt title and a one-line summary.
struct DemoPageHead<Extra: View>: View {
    let title: String
    let summary: Text
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.47)
                .foregroundStyle(Theme.Palette.textPrimary)
            summary
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            extra
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 22, leading: 28, bottom: 18, trailing: 28))
    }
}

extension DemoPageHead where Extra == EmptyView {
    init(title: String, summary: Text) {
        self.init(title: title, summary: summary) { EmptyView() }
    }
}

/// `.sec-h`: 13 pt group title, quiet count, optional meta and trailing controls.
struct DemoSectionHead<Trailing: View>: View {
    let title: String
    var count: Int?
    var meta: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            if let count {
                Text("\(count)").font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            if let meta {
                Text(meta).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .frame(height: 30)
    }
}

extension DemoSectionHead where Trailing == EmptyView {
    init(title: String, count: Int? = nil, meta: String? = nil) {
        self.init(title: title, count: count, meta: meta) { EmptyView() }
    }
}

/// `.glyph`: monochrome symbol on a sunken rounded square.
struct DemoGlyph: View {
    let symbol: String
    var size: CGFloat = 32
    var tint: Color = Theme.Palette.textSecondary

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.47, weight: .regular))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(shape.fill(Theme.Palette.sunken))
            .overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
    }
}

/// `.sev`: 8 pt severity dot; `ring` draws the hollow "couldn't check" variant.
struct DemoSeverityDot: View {
    let tint: Color
    var isRing = false

    var body: some View {
        Group {
            if isRing {
                Circle().strokeBorder(tint, lineWidth: 1.5)
            } else {
                Circle().fill(tint)
            }
        }
        .frame(width: 8, height: 8)
    }
}

/// `kbd`: keyboard key cap.
struct Kbd: View {
    let keys: String

    var body: some View {
        Text(verbatim: keys)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.horizontal, 4)
            .frame(minWidth: 18, minHeight: 18)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.sunken)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Theme.Palette.hairlineStrong).frame(height: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            )
    }
}

/// `.hints span`: key caps followed by what they do.
struct DemoKeyHint: View {
    let keys: [String]
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { Kbd(keys: $0) }
            Text(label)
        }
        .font(.system(size: 11))
        .foregroundStyle(Theme.Palette.textTertiary)
        .fixedSize()
    }
}

/// `.link`: accent text button, optionally with the "opens elsewhere" arrow.
struct DemoLinkButton: View {
    let title: String
    var isExternal = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 1) {
                Text(title)
                if isExternal {
                    Image(systemName: "arrow.up.forward.square").font(.system(size: 10, weight: .medium))
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(isHovered ? Theme.Palette.brandHover : Theme.Palette.brand)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

/// `.card`: grouped list container.
private struct DemoCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        content
            .background(shape.fill(Theme.Palette.card))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 0.5).allowsHitTesting(false))
    }
}

/// Row separator that starts after the leading glyph (`.row + .row::before`).
struct DemoRowSeparator: View {
    let leading: CGFloat

    var body: some View {
        Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.leading, leading)
    }
}

extension View {
    func demoCard() -> some View { modifier(DemoCardModifier()) }
}

/// `.seg.sm`: small segmented filter with counts.
struct DemoSegmented<Option: Hashable>: View {
    struct Item {
        let option: Option
        let title: String
        var count: Int?
        var countTint: Color?
    }

    let items: [Item]
    @Binding var selection: Option

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.option) { item in
                Button { selection = item.option } label: { label(item) }
                    .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.track))
    }

    private func label(_ item: Item) -> some View {
        let isOn = item.option == selection
        return HStack(spacing: 4) {
            Text(item.title).foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            if let count = item.count {
                Text("\(count)")
                    .fontWeight(item.countTint == nil ? .regular : .semibold)
                    .foregroundStyle(item.countTint ?? Theme.Palette.textTertiary)
            }
        }
        .font(.system(size: 11.5).monospacedDigit())
        .padding(.horizontal, 9)
        .frame(height: 20)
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

/// `.insp-badge`: tinted capsule under the inspector title.
struct DemoBadge: View {
    let title: String
    var symbol: String?
    let tint: Color
    /// Muted badges use the sunken fill and secondary text.
    var isMuted = false

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)) }
            Text(title)
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(isMuted ? Theme.Palette.textSecondary : tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(Capsule().fill(isMuted ? Theme.Palette.sunken : tint.opacity(0.1)))
        .overlay(Capsule().strokeBorder(isMuted ? Theme.Palette.hairlineStrong : tint.opacity(0.3), lineWidth: 0.5))
    }
}
