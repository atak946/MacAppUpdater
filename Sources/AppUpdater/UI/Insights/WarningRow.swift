import AppKit
import AppUpdaterCore
import SwiftUI

/// What the warning list and inspector can do; the page owns persistence, selection and navigation.
struct WarningRowActions {
    let select: (AppWarningEntry) -> Void
    let selectApp: (InstalledApp) -> Void
    let dismiss: (AppWarningEntry) -> Void
    let restore: (AppWarningEntry) -> Void
    let hideCategory: (WarningCategory) -> Void
    let showCategory: (WarningCategory) -> Void
    let restoreAll: () -> Void
    let toggleCollapsed: (WarningCategoryGroup) -> Void
}

/// `.wrow`: icon with a severity badge, app name over "title · explanation", the version and a
/// dismiss button on hover; dismissed rows are dimmed with "Restore". Click selects, double-click opens.
struct WarningRow: View {
    let entry: AppWarningEntry
    let isSelected: Bool
    let isDismissed: Bool
    let actions: WarningRowActions

    @State private var isHovered = false

    private var severity: WarningSeverity { entry.warning.severity }
    private var category: WarningCategory { entry.warning.kind.category }

    var body: some View {
        HStack(spacing: 12) {
            WarningAppIcon(app: entry.app, severity: severity, ringColor: isSelected ? Theme.Palette.canvas : Theme.Palette.card)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.app.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                subline
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(entry.app.shortVersion)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 96, alignment: .trailing)
            trailing
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(minHeight: 54)
        .background(background)
        .contentShape(Rectangle())
        .opacity(isDismissed ? 0.55 : 1)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
        .onTapGesture(count: 2) { actions.selectApp(entry.app) }
        .onTapGesture { actions.select(entry) }
        .contextMenu { contextMenu }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }

    private var background: Color {
        if isSelected { return Theme.Palette.selectionFill }
        return isHovered ? Theme.Palette.hoverFill : .clear
    }

    /// "Developer changed · Signed by team …": the warning in its severity color, then the explanation.
    private var subline: some View {
        let titleColor = severity == .info ? Theme.Palette.textPrimary : InsightsStyle.tint(for: severity)
        return (
            Text(entry.warning.title).fontWeight(.medium).foregroundColor(titleColor)
                + Text(verbatim: " · ").foregroundColor(Theme.Palette.textTertiary)
                + Text(entry.warning.explanation).foregroundColor(Theme.Palette.textSecondary)
        )
        .font(.system(size: 11.5))
        .truncationMode(.tail)
    }

    @ViewBuilder
    private var trailing: some View {
        if isDismissed {
            Button(String(localized: "Restore")) { actions.restore(entry) }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .frame(width: 64, alignment: .trailing)
        } else {
            Button { actions.dismiss(entry) } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(WarningIconButtonStyle())
            .help(String(localized: "Dismiss this warning  ⌫"))
            .accessibilityLabel(String(localized: "Dismiss"))
            .opacity(isHovered ? 1 : 0)
        }
    }

    @ViewBuilder
    private var contextMenu: some View {
        if isDismissed {
            Button(String(localized: "Restore Warning")) { actions.restore(entry) }
        } else {
            Button(String(localized: "Dismiss")) { actions.dismiss(entry) }
            Button(String(localized: "Hide All “\(category.copy.title)”")) { actions.hideCategory(category) }
        }
        Divider()
        Button(String(localized: "Show App Details")) { actions.selectApp(entry.app) }
        Button(String(localized: "Reveal in Finder")) {
            NSWorkspace.shared.activateFileViewerSelecting([entry.app.url])
        }
    }
}

/// `.ico-btn`: 26 × 24 borderless icon button with a hover fill.
struct WarningIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        StyleBody(configuration: configuration)
    }

    private struct StyleBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(isHovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .frame(width: 26, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isHovered || configuration.isPressed ? Theme.Palette.hoverFill : .clear)
                )
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }
    }
}

/// `.aicon`: app icon with a round severity badge in the corner (14 pt on rows, 22 pt in the inspector).
struct WarningAppIcon: View {
    let app: InstalledApp
    let severity: WarningSeverity
    var size: CGFloat = 32
    /// The badge's outline, matching what is behind the icon.
    var ringColor: Color = Theme.Palette.card

    private var badgeSize: CGFloat { size >= 64 ? 22 : 14 }
    private var badgeOffset: CGFloat { size >= 64 ? 4 : 3 }

    var body: some View {
        Image(nsImage: InsightsStyle.icon(for: app))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: InsightsStyle.badgeSymbol(for: severity))
                    .font(.system(size: badgeSize * 0.55, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(Circle().fill(InsightsStyle.badgeFill(for: severity)))
                    .background(Circle().stroke(ringColor, lineWidth: size >= 64 ? 4 : 3))
                    .offset(x: badgeOffset, y: badgeOffset)
            }
            .accessibilityHidden(true)
    }
}
