import AppKit
import AppUpdaterCore
import SwiftUI

/// "No update source": why, one row per app with its fixes, and how many ignored apps are hidden.
struct CoverageUntrackedSection: View {
    let apps: [InstalledApp]
    let ignoredCount: Int
    let data: CoverageData
    let selection: CoverageSelection?
    let actions: CoverageActions
    let onSelect: (CoverageSelection) -> Void
    let onShowExcluded: () -> Void

    /// The hovered row also hides the separator of the row below it.
    @State private var hoveredID: String?

    private func isHighlighted(_ id: String) -> Bool {
        id == hoveredID || selection == .untracked(id)
    }

    var body: some View {
        CoverageSection(head: CoverageSectionHead(
            title: String(localized: "No update source"), count: apps.count,
            hint: String(localized: "Never checked for updates")
        )) {
            CoverageStateNote(
                symbol: "questionmark",
                tint: Theme.Palette.warning,
                meaning: String(localized: "No update source recognised these apps, so they are never checked."),
                remedy: String(localized: "Map an app to the GitHub repository it’s released from, look it up on Homebrew, or ignore it if you update it yourself.")
            )
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                UntrackedAppRow(
                    app: app,
                    icon: data.icon(for: app),
                    isSelected: selection == .untracked(app.bundleIdentifier),
                    showsSeparator: index > 0 && !isHighlighted(apps[index - 1].bundleIdentifier),
                    actions: actions,
                    onHoverChange: { hovering in
                        if hovering { hoveredID = app.bundleIdentifier } else if hoveredID == app.bundleIdentifier { hoveredID = nil }
                    }
                ) { onSelect(.untracked(app.bundleIdentifier)) }
                .id(CoverageSelection.untracked(app.bundleIdentifier))
            }
            if ignoredCount > 0 {
                footer
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.slash").font(.system(size: 11))
            Text(ignoredCount == 1
                 ? String(localized: "1 ignored app is hidden.")
                 : String(localized: "\(ignoredCount) ignored apps are hidden."))
            CoverageChevronLink(title: String(localized: "Include them again from Excluded"), action: onShowExcluded)
            Spacer(minLength: 0)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(Theme.Palette.textTertiary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

/// `.lrow.urow`: icon · name over bundle id · hover fixes · version · "Map to GitHub…".
private struct UntrackedAppRow: View {
    let app: InstalledApp
    let icon: NSImage
    let isSelected: Bool
    let showsSeparator: Bool
    let actions: CoverageActions
    let onHoverChange: (Bool) -> Void
    let onSelect: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            CoverageAppIcon(image: icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(app.bundleIdentifier)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            hoverActions
            Text(app.shortVersion)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .frame(width: 76, alignment: .trailing)
            Button("Map to GitHub…") { actions.mapGitHubRepo(app) }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .help(String(localized: "Check this app against the releases of a GitHub repository"))
                .frame(width: 124, alignment: .trailing)
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .frame(minHeight: 56)
        .background(isSelected ? Theme.Palette.selectionFill : isHovered ? Theme.Palette.hoverFill : .clear)
        .overlay(alignment: .top) {
            if showsSeparator, !isSelected, !isHovered {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.leading, 60)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { hovering in
            isHovered = hovering
            onHoverChange(hovering)
        }
        .animation(Theme.Motion.hover, value: isHovered)
        .contextMenu { menuItems }
    }

    /// Less frequent fixes, shown while the row is hovered or selected (also in the context menu).
    private var hoverActions: some View {
        let isVisible = isHovered || isSelected
        return HStack(spacing: 2) {
            CoverageIconAction(title: String(localized: "Search Homebrew"), symbol: "magnifyingglass") {
                actions.searchHomebrew(app)
            }
            CoverageIconAction(title: String(localized: "Report Missing App"), symbol: "exclamationmark.bubble") {
                actions.reportMissing(app)
            }
            CoverageIconAction(title: String(localized: "Ignore"), symbol: "eye.slash") {
                actions.ignore(app)
            }
        }
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
    }

    @ViewBuilder
    private var menuItems: some View {
        Button("Map to GitHub…", systemImage: "chevron.left.forwardslash.chevron.right") { actions.mapGitHubRepo(app) }
        Button("Search Homebrew", systemImage: "magnifyingglass") { actions.searchHomebrew(app) }
        Button("Report Missing App", systemImage: "exclamationmark.bubble") { actions.reportMissing(app) }
        Divider()
        Button("Ignore", systemImage: "eye.slash") { actions.ignore(app) }
        Button("Show Details", systemImage: "info.circle") { actions.selectApp(app) }
    }
}
