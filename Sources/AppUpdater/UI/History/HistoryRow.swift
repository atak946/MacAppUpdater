import AppKit
import AppUpdaterCore
import SwiftUI

/// Column widths shared by the history rows and their column header (demo `.cols`).
enum HistoryTableMetrics {
    static let leading: CGFloat = 16
    static let trailing: CGFloat = 14
    static let icon: CGFloat = 32
    static let versionWidth: CGFloat = 168
    static let outcomeWidth: CGFloat = 92
    static let timeWidth: CGFloat = 40
    static let actionWidth: CGFloat = 84
    static let gap: CGFloat = 12
    /// `.lrow + .lrow::before { left: 60px }`.
    static let dividerInset: CGFloat = 60
}

/// `.thead-h`: Application · Version · Result · Time.
struct HistoryColumnHeader: View {
    var body: some View {
        HStack(spacing: HistoryTableMetrics.gap) {
            Color.clear.frame(width: HistoryTableMetrics.icon, height: 1)
            Text("Application").frame(maxWidth: .infinity, alignment: .leading)
            Text("Version").frame(width: HistoryTableMetrics.versionWidth, alignment: .leading)
            Text("Result").frame(width: HistoryTableMetrics.outcomeWidth, alignment: .leading)
            Text("Time").frame(width: HistoryTableMetrics.timeWidth, alignment: .trailing)
            Color.clear.frame(width: HistoryTableMetrics.actionWidth, height: 1)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.Palette.textTertiary)
        .padding(.leading, HistoryTableMetrics.leading)
        .padding(.trailing, HistoryTableMetrics.trailing)
        .frame(height: 28)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .accessibilityHidden(true)
    }
}

/// `.lrow.hrow`: icon · name over source or failure · version change · result · time · actions.
struct HistoryRow: View {
    let entry: UpdateHistoryEntry
    let isSelected: Bool
    let isHovered: Bool
    let isWaiting: Bool
    let actions: HistoryPageActions
    var onShowApp: ((UpdateHistoryEntry) -> Void)?

    private var style: HistoryOutcomeStyle { HistoryOutcomeStyle(entry.outcome) }
    private var isFailure: Bool { HistoryPageContent.isFailure(entry) }

    var body: some View {
        HStack(spacing: HistoryTableMetrics.gap) {
            HistoryAppIcon(url: actions.appURL(entry.bundleID), size: HistoryTableMetrics.icon)
            nameColumn.frame(maxWidth: .infinity, alignment: .leading)
            VersionChangeText.text(
                from: entry.fromVersion, to: entry.toVersion,
                arrow: entry.outcome == .rolledBack ? .undo : .forward, arrowSpacing: 5
            )
            .font(.system(size: 12))
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(width: HistoryTableMetrics.versionWidth, alignment: .leading)
            HistoryOutcomeLabel(style: style)
                .frame(width: HistoryTableMetrics.outcomeWidth, alignment: .leading)
            Text(verbatim: HistoryDates.time(entry.date))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: HistoryTableMetrics.timeWidth, alignment: .trailing)
            rowActions.frame(width: HistoryTableMetrics.actionWidth, alignment: .trailing)
        }
        .padding(.leading, HistoryTableMetrics.leading)
        .padding(.trailing, HistoryTableMetrics.trailing)
        .padding(.vertical, isFailure ? 9 : 0)
        .frame(minHeight: 52)
        .background(isSelected ? Theme.Palette.selectionFill : (isHovered ? Theme.Palette.hoverFill : .clear))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var nameColumn: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: entry.appName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            subline.font(.system(size: 11.5))
        }
    }

    @ViewBuilder
    private var subline: some View {
        switch entry.outcome {
        case .failed(let message):
            Text(verbatim: message)
                .foregroundStyle(isWaiting ? Theme.Palette.danger : Theme.Palette.textSecondary)
                .lineLimit(2)
                .help(message)
        case .rolledBack:
            Text("Restored from backup").foregroundStyle(Theme.Palette.textSecondary).lineLimit(1)
        case .succeeded:
            if let detail = HistoryFormat.sourceAndSize(entry) {
                Text(verbatim: detail).foregroundStyle(Theme.Palette.textSecondary).lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var rowActions: some View {
        let isRevealed = isHovered || isSelected
        switch entry.outcome {
        case .failed:
            if isWaiting, let retry = actions.retry {
                Button(actions.isRetrying(entry) ? String(localized: "Updating…") : String(localized: "Try Again")) {
                    retry(entry)
                }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .disabled(actions.isRetrying(entry))
                .fixedSize()
            }
        case .rolledBack:
            if let update = actions.skippableUpdate(entry) {
                Button(String(localized: "Skip \(entry.fromVersion)")) { actions.skip(update) }
                    .buttonStyle(.secondary)
                    .controlSize(.small)
                    .fixedSize()
                    .opacity(isRevealed ? 1 : 0)
            }
        case .succeeded:
            HStack(spacing: 4) {
                if let url = entry.releaseNotesURL, let openNotes = actions.openReleaseNotes {
                    HistoryIconButton(symbol: "doc.text", help: String(localized: "Release notes")) { openNotes(url) }
                }
                if let onShowApp, actions.appURL(entry.bundleID) != nil {
                    HistoryIconButton(symbol: "arrow.up.forward.app", help: String(localized: "Show \(entry.appName)  ↩")) {
                        onShowApp(entry)
                    }
                }
            }
            .opacity(isRevealed ? 1 : 0)
        }
    }
}

/// `.ico-btn`: 26 × 24 borderless icon button.
struct HistoryIconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(isHovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
    }
}

/// `.res`: a 6 pt semantic dot with the outcome in words.
struct HistoryOutcomeLabel: View {
    let style: HistoryOutcomeStyle

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(style.tint).frame(width: 6, height: 6)
            Text(style.label)
                .font(.system(size: 12, weight: style.isQuiet ? .regular : .medium))
                .foregroundStyle(style.isQuiet ? Theme.Palette.textSecondary : style.tint)
                .lineLimit(1)
        }
    }
}

/// Label, symbol and tint for an entry outcome.
struct HistoryOutcomeStyle {
    let label: String
    let symbol: String
    let tint: Color
    /// Success is the normal case: its label stays neutral, only the dot carries the color.
    let isQuiet: Bool

    init(_ outcome: UpdateHistoryEntry.Outcome) {
        switch outcome {
        case .succeeded:
            label = String(localized: "Updated")
            symbol = "checkmark"
            tint = Theme.Palette.success
            isQuiet = true
        case .failed:
            label = String(localized: "Failed")
            symbol = "xmark.circle"
            tint = Theme.Palette.danger
            isQuiet = false
        case .rolledBack:
            label = String(localized: "Rolled back")
            symbol = "arrow.uturn.backward"
            tint = Theme.Palette.warning
            isQuiet = false
        }
    }
}

/// The app's icon from its bundle; a dashed placeholder when the app is gone.
struct HistoryAppIcon: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        Group {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().interpolation(.high)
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
