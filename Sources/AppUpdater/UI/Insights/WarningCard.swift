import AppUpdaterCore
import SwiftUI

/// One warning: app icon with a severity badge, title, explanation and suggested action.
/// Standalone it draws a quiet semantic callout card; `isEmbedded` renders it as a list row.
struct WarningCard: View {
    let entry: AppWarningEntry
    let onSelectApp: (InstalledApp) -> Void
    var isEmbedded = false

    @State private var isHovered = false

    private var tint: Color { InsightsStyle.color(for: entry.warning.severity) }

    var body: some View {
        Button { onSelectApp(entry.app) } label: {
            HStack(alignment: .top, spacing: Theme.Spacing.m) {
                WarningAppIcon(app: entry.app, severity: entry.warning.severity)
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    HStack(spacing: Theme.Spacing.s) {
                        Text(entry.app.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .lineLimit(1)
                        StatusPill(title: entry.warning.title, tint: tint)
                    }
                    Text(entry.warning.explanation)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Label(entry.warning.suggestedAction, systemImage: "arrow.turn.down.right")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.Palette.textTertiary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .opacity(isHovered ? 1 : 0)
                    .offset(x: isHovered ? 0 : -3)
            }
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { background }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
    }

    @ViewBuilder
    private var background: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous)
        if isEmbedded {
            shape.fill(isHovered ? Theme.Palette.hoverFill : .clear)
        } else {
            shape
                .fill(tint.opacity(isHovered ? 0.09 : 0.06))
                .overlay(shape.strokeBorder(tint.opacity(0.22), lineWidth: 0.5))
        }
    }
}
