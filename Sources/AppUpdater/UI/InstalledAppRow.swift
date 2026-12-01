import AppKit
import AppUpdaterCore
import SwiftUI

/// Column grid shared by the Applications header and rows (demo `--cols: 28px 1fr 200px 142px 56px`, gap 12).
enum AppListMetrics {
    static let icon: CGFloat = 28
    static let version: CGFloat = 200
    static let status: CGFloat = 142
    static let actions: CGFloat = 56
    static let gap: CGFloat = 12
    static let leading: CGFloat = 10
    static let trailing: CGFloat = 8
    static let rowHeight: CGFloat = 46
    /// Hairlines start under the name, past the icon (`left: 50px`).
    static let separatorInset: CGFloat = leading + icon + gap
}

/// Quiet status: a small tinted glyph and a label; color only where it carries meaning.
struct AppStatusLabel: View {
    let title: String
    let symbol: String
    var tint: Color = Theme.Palette.textTertiary
    /// Text color; defaults to secondary so only the glyph is tinted.
    var textTint: Color = Theme.Palette.textSecondary

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(textTint)
                .lineLimit(1)
        }
    }
}

/// Everything one row shows, resolved by the page so the row stays a plain view.
struct InstalledAppRowModel {
    let app: InstalledApp
    let icon: NSImage
    /// Set when an update is available: the version column shows the jump.
    let newVersion: String?
    let status: AppListStatus
    let statusSubtitle: String
    let warnings: [AppWarning]
    let isOrganizationLocked: Bool
}

/// `.arow`: icon, name over bundle ID, version (or the jump), status over source, and the
/// info / more buttons that show on hover and on the selected row.
struct InstalledAppRow<Menu: View>: View {
    let model: InstalledAppRowModel
    let isSelected: Bool
    let isHovered: Bool
    let showsSeparator: Bool
    let onHover: (Bool) -> Void
    let onSelect: () -> Void
    let onShowDetails: () -> Void
    /// Same items as the context menu, behind the "More" button.
    @ViewBuilder var menu: Menu

    private var app: InstalledApp { model.app }

    var body: some View {
        HStack(spacing: AppListMetrics.gap) {
            Image(nsImage: model.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: AppListMetrics.icon, height: AppListMetrics.icon)
            nameColumn
            versionColumn
                .frame(width: AppListMetrics.version, alignment: .leading)
            AppStatusCell(
                status: model.status, subtitle: model.statusSubtitle,
                warnings: model.warnings, isLocked: model.isOrganizationLocked
            )
            .frame(width: AppListMetrics.status, alignment: .leading)
            actions
                .frame(width: AppListMetrics.actions, alignment: .trailing)
        }
        .padding(.leading, AppListMetrics.leading)
        .padding(.trailing, AppListMetrics.trailing)
        .frame(height: AppListMetrics.rowHeight)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(background))
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5)
                    .padding(.leading, AppListMetrics.separatorInset)
                    .padding(.trailing, AppListMetrics.trailing)
            }
        }
        .contentShape(Rectangle())
        .onHover(perform: onHover)
        .onTapGesture(perform: onSelect)
        .help(app.url.path)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text("Show Details"), onShowDetails)
    }

    private var background: Color {
        if isSelected { return Theme.Palette.selectionFill }
        return isHovered ? Theme.Palette.hoverFill : .clear
    }

    private var nameColumn: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(app.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(app.bundleIdentifier)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var versionColumn: some View {
        if let newVersion = model.newVersion {
            HStack(spacing: 4) {
                Text(app.shortVersion)
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .truncationMode(.middle)
                Text(verbatim: "→").foregroundStyle(Theme.Palette.textTertiary)
                VersionDiffText(old: app.shortVersion, new: newVersion)
                    .fixedSize()
            }
            .lineLimit(1)
            .font(.system(size: 12).monospacedDigit())
            .help("Update available: \(app.shortVersion) → \(newVersion)")
        } else {
            Text(app.shortVersion)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var actions: some View {
        HStack(spacing: 0) {
            Button(action: onShowDetails) { Image(systemName: "info.circle") }
                .buttonStyle(AppRowIconButtonStyle())
                .help("Show Details (⌘I)")
            SwiftUI.Menu { menu } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 26, height: 24)
            .help("More")
            .accessibilityLabel(Text("More"))
        }
        .opacity(isHovered || isSelected ? 1 : 0)
        .accessibilityHidden(!(isHovered || isSelected))
    }
}

/// `.st`: status glyph and label over the source in small tertiary type.
struct AppStatusCell: View {
    let status: AppListStatus
    let subtitle: String
    var warnings: [AppWarning] = []
    var isLocked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: status.symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(status.tint)
                    .frame(width: 12)
                Text(status.title)
                    .font(.system(size: 12, weight: status == .security ? .medium : .regular))
                    .foregroundStyle(status.labelTint)
                if isLocked {
                    Image(systemName: "lock")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(status.tint)
                        .help("Ignored by your organization")
                }
                if !warnings.isEmpty { warningBadge }
            }
            .lineLimit(1)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
                    .padding(.leading, 17)
            }
        }
    }

    /// `.wb`: amber triangle with the count when there is more than one warning.
    private var warningBadge: some View {
        HStack(spacing: 2) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 10.5, weight: .semibold))
            if warnings.count > 1 {
                Text(verbatim: "\(warnings.count)").font(.system(size: 11, weight: .semibold))
            }
        }
        .foregroundStyle(Theme.Palette.warning)
        .padding(.leading, 3)
        .help(warnings.map(\.title).joined(separator: "\n"))
    }
}

/// `.ico-btn`: 26 × 24 borderless glyph button with a hover fill.
struct AppRowIconButtonStyle: ButtonStyle {
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, isDestructive: isDestructive)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let isDestructive: Bool
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 14))
                .foregroundStyle(foreground)
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }

        private var foreground: Color {
            guard isHovered || configuration.isPressed else { return Theme.Palette.textSecondary }
            return isDestructive ? Theme.Palette.danger : Theme.Palette.textPrimary
        }
    }
}
