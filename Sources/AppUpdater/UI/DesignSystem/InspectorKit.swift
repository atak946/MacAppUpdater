import AppKit
import SwiftUI

// The demo's right-hand inspector (`.inspector`, 276 pt): scrolling body, pinned footer with actions
// and keyboard hints. Shared by every page that has one.

/// `.insp-body` + `.insp-foot`.
struct InspectorLayout<Content: View, Footer: View>: View {
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .padding(EdgeInsets(top: 24, leading: 20, bottom: 16, trailing: 20))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            VStack(alignment: .leading, spacing: 0) { footer }
                .padding(EdgeInsets(top: 12, leading: 20, bottom: 16, trailing: 20))
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        }
    }
}

/// `.insp-hero`: centred icon, title, subtitle and an optional badge.
struct InspectorHero<Media: View, Badge: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var media: Media
    @ViewBuilder var badge: Badge

    var body: some View {
        VStack(spacing: 0) {
            media.padding(.bottom, 10)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.top, 1)
            badge.padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 18)
    }
}

/// `.kv`: label / value pairs, values right-aligned.
struct InspectorFacts: View {
    struct Row: Identifiable {
        let label: String
        let value: String
        var tint: Color?
        /// `dt.full` + `dd.mono`: the value goes on its own line in monospace (paths).
        var isBlock = false
        var id: String { label }
    }

    let rows: [Row]

    var body: some View {
        VStack(spacing: 9.3) {
            ForEach(rows) { row in
                if row.isBlock {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.label).foregroundStyle(Theme.Palette.textSecondary)
                        Text(row.value)
                            .font(.system(size: 11, design: .monospaced))
                            .lineSpacing(2)
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(row.label).foregroundStyle(Theme.Palette.textSecondary)
                    Spacer(minLength: 0)
                    Text(row.value)
                        .fontWeight(row.tint == nil ? .regular : .medium)
                        .foregroundStyle(row.tint ?? Theme.Palette.textPrimary)
                        .multilineTextAlignment(.trailing)
                }
                }
            }
        }
        .font(.system(size: 12))
        .padding(.vertical, 15)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

/// `.guide`: a titled paragraph block, optionally with "Learn More".
struct InspectorGuide<Content: View>: View {
    let title: String
    var learnMoreURL: URL?
    var isFirst = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                Spacer(minLength: 0)
                if let learnMoreURL {
                    DemoLinkButton(title: String(localized: "Learn More"), isExternal: true) {
                        NSWorkspace.shared.open(learnMoreURL)
                    }
                }
            }
            content
        }
        .padding(.top, 14)
        .padding(.bottom, 2)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

/// `.guide p`.
struct InspectorParagraph: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12.5))
            .lineSpacing(4)
            .foregroundStyle(Theme.Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 10)
    }
}

/// `.steps`: numbered steps; `**bold**` marks setting names.
struct InspectorSteps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 7) {
                    Text(verbatim: "\(index + 1)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(Theme.Palette.sunken))
                        .overlay(Circle().strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 0.5))
                        .padding(.top, 1)
                    Text(SecurityMarkdown.attributed(step, size: 12.5))
                        .font(.system(size: 12.5))
                        .lineSpacing(3)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.bottom, 10)
    }
}

/// `.insp-h`: a bold list title with a separator above.
struct InspectorListHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

/// One `.ilist` entry.
struct InspectorListItem: Identifiable {
    enum Icon {
        case image(NSImage)
        case glyph(String)
    }

    let id: String
    let icon: Icon
    let title: String
    let subtitle: String
    let subtitleTint: Color
    let action: () -> Void
}

/// `.ilist`: 40 pt rows with a 22 pt icon and a small "Remove…" button.
struct InspectorList: View {
    let items: [InspectorListItem]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                HStack(spacing: 8) {
                    icon(item.icon)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.title).font(.system(size: 12, weight: .medium))
                        Text(item.subtitle).font(.system(size: 11)).foregroundStyle(item.subtitleTint)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Remove…", action: item.action).buttonStyle(.secondary).controlSize(.small)
                }
                .frame(minHeight: 40)
                .overlay(alignment: .top) {
                    if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                }
            }
        }
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func icon(_ icon: InspectorListItem.Icon) -> some View {
        switch icon {
        case .image(let image):
            Image(nsImage: image).resizable().interpolation(.high).frame(width: 22, height: 22)
        case .glyph(let symbol):
            DemoGlyph(symbol: symbol, size: 22)
        }
    }
}

/// `.hints`: keyboard hints under the inspector actions.
struct InspectorHints: View {
    let hints: [([String], String)]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(hints, id: \.1) { hint in DemoKeyHint(keys: hint.0, label: hint.1) }
        }
        .padding(.top, 12)
    }
}

/// `.insp-empty`: nothing selected yet.
struct InspectorEmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            DemoGlyph(symbol: symbol, size: 48)
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Inspector footer buttons side by side like the demo; stacked when a translation doesn't fit,
/// so labels are never cut off.
struct InspectorButtonRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { content }
            VStack(spacing: 8) { content }
        }
    }
}
