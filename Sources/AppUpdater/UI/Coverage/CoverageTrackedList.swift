import AppKit
import AppUpdaterCore
import SwiftUI

/// "Tracked apps by source": one group per source with its apps as a three-column grid of chips.
struct CoverageTrackedSection: View {
    let sources: [SourceCoverage]
    let count: Int
    let data: CoverageData
    let selection: CoverageSelection?
    let expanded: Set<UpdateSourceKind>
    let onExpand: (UpdateSourceKind) -> Void
    let onSelect: (CoverageSelection) -> Void

    /// Groups longer than this show `limit - 1` apps and a "Show N more" chip.
    static let limit = 6

    var body: some View {
        CoverageSection(head: CoverageSectionHead(
            title: String(localized: "Tracked apps by source"), count: count,
            meta: String(localized: "Click an app for details")
        )) {
            ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                group(source)
                    .overlay(alignment: .top) {
                        if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                    }
                    .id(Self.anchor(source.source))
            }
        }
    }

    static func anchor(_ kind: UpdateSourceKind) -> String { "coverage.source.\(kind.rawValue)" }

    /// The apps a group shows, so keyboard navigation can follow what is on screen.
    static func shownApps(_ source: SourceCoverage, expanded: Set<UpdateSourceKind>) -> [InstalledApp] {
        let isOpen = expanded.contains(source.source) || source.apps.count <= limit
        return isOpen ? source.apps : Array(source.apps.prefix(limit - 1))
    }

    private func group(_ source: SourceCoverage) -> some View {
        let shown = Self.shownApps(source, expanded: expanded)
        let hidden = source.apps.count - shown.count
        return VStack(alignment: .leading, spacing: 4) {
            header(source)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .leading), count: 3),
                alignment: .leading,
                spacing: 1
            ) {
                ForEach(shown) { app in
                    let item = CoverageSelection.tracked(source.source, app.bundleIdentifier)
                    TrackedAppChip(app: app, icon: data.icon(for: app), isSelected: selection == item) { onSelect(item) }
                        .id(item)
                }
                if hidden > 0 {
                    ShowMoreChip(count: hidden) { onExpand(source.source) }
                }
            }
            .padding(.leading, 26)
        }
        .padding(EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 14))
    }

    private func header(_ source: SourceCoverage) -> some View {
        HStack(spacing: 10) {
            DemoGlyph(symbol: source.source.coverageSymbol, size: 24)
            Text(source.source.coverageLabel)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(source.source.coverageDescription)
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(source.apps.count == 1 ? String(localized: "1 app") : String(localized: "\(source.apps.count) apps"))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .frame(height: 30)
        .accessibilityElement(children: .combine)
    }
}

/// `.achip`: icon, name and quiet version; selects the app for the inspector.
private struct TrackedAppChip: View {
    let app: InstalledApp
    let icon: NSImage
    let isSelected: Bool
    let onSelect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                CoverageAppIcon(image: icon, size: 20)
                Text(app.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Text(app.shortVersion)
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fill))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(String(localized: "Show details"))
    }

    private var fill: Color {
        isSelected ? Theme.Palette.selectionFill : isHovered ? Theme.Palette.hoverFill : .clear
    }
}

/// `.achip.more`: "+6  Show 6 more".
private struct ShowMoreChip: View {
    let count: Int
    let onExpand: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: 8) {
                Text(verbatim: "+\(count)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: 20, height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 1))
                Text("Show \(count) more")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.Palette.brand)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

extension UpdateSourceKind {
    /// Lookups instead of switches so new source kinds never break the Coverage page.
    private static let coverageLabels: [UpdateSourceKind: String] = [
        .sparkle: "Sparkle", .homebrew: "Homebrew", .github: "GitHub",
        .appStore: "App Store", .electron: "Electron", .vendor: String(localized: "Vendor feed"),
    ]

    private static let coverageDescriptions: [UpdateSourceKind: String] = [
        .sparkle: String(localized: "The app’s own Sparkle update feed"),
        .homebrew: String(localized: "Matched to a Homebrew cask"),
        .github: String(localized: "Releases of the app’s GitHub repository"),
        .appStore: String(localized: "Updated through the Mac App Store"),
        .electron: String(localized: "The app’s built-in Electron update feed"),
        .vendor: String(localized: "The vendor’s official release feed"),
    ]

    private static let coverageSymbols: [UpdateSourceKind: String] = [
        .sparkle: "sparkles", .homebrew: "mug", .github: "chevron.left.forwardslash.chevron.right",
        .appStore: "bag", .electron: "atom", .vendor: "building.2",
    ]

    var coverageLabel: String { Self.coverageLabels[self] ?? rawValue.capitalized }
    var coverageDescription: String { Self.coverageDescriptions[self] ?? "" }
    var coverageSymbol: String { Self.coverageSymbols[self] ?? "arrow.down.circle" }
}
