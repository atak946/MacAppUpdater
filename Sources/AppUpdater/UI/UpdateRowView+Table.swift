import AppUpdaterCore
import SwiftUI

/// Column widths of the demo `.row` grid (`16px 32px 1fr 184px 60px 96px`, gap 12).
enum UpdatesTableMetrics {
    static let checkbox: CGFloat = 16
    static let icon: CGFloat = 32
    static let versionWidth: CGFloat = 184
    static let sizeWidth: CGFloat = 60
    static let actionWidth: CGFloat = 96
    static let gap: CGFloat = 12
    static let rowHeight: CGFloat = 54
    static let leadingInset: CGFloat = 10
    static let trailingInset: CGFloat = 8
    /// Hairline between rows starts after the icon (`left: 70px`).
    static let separatorInset: CGFloat = leadingInset + checkbox + gap + icon + gap - 2
}

/// Updates page row (demo `.row`), everything after the checkbox: icon, name over
/// "source · 2 days ago", version change, size and the action column.
extension UpdateRowView {
    var tableLayout: some View {
        HStack(spacing: UpdatesTableMetrics.gap) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: UpdatesTableMetrics.icon, height: UpdatesTableMetrics.icon)
                .opacity(installState == .installed ? 0.55 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(update.app.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                tableSubline
                    .font(.system(size: 11.5))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VersionChangeText.text(from: update.app.shortVersion, to: update.newVersion)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: UpdatesTableMetrics.versionWidth, alignment: .leading)
            Text(downloadSize ?? "")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .frame(width: UpdatesTableMetrics.sizeWidth, alignment: .trailing)
            // Demo `.act .btn`: the plain Update appears on hover; actions that need the user stay visible.
            tableAction
                .fixedSize()
                .opacity(isQuietAction && !isHovered ? 0 : 1)
                .frame(width: UpdatesTableMetrics.actionWidth, alignment: .trailing)
        }
        .frame(height: UpdatesTableMetrics.rowHeight)
    }

    /// The ordinary "Update" button, which the table hides until the row is hovered.
    var isQuietAction: Bool {
        installState == .pending && attentionReason == nil && !opensVendorPage
    }

    /// "Sparkle · 4 days ago", the amber reason it needs the user, or what is going on right now.
    @ViewBuilder
    var tableSubline: some View {
        switch installState {
        case .installing:
            Text("Verifying signature and installing…")
                .foregroundStyle(Theme.Palette.textSecondary)
        case .failed(let message), .needsManualAction(let message):
            warning(message, symbol: "exclamationmark.triangle")
        default:
            if let attentionReason {
                warning(attentionReason, symbol: attentionSymbol ?? "exclamationmark.triangle")
            } else {
                Text(([update.source.displayName] + [autoInstallHint ?? relativeDate].compactMap { $0 }).joined(separator: " · "))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
    }

    /// `.name small.warn`: amber text after a 12 pt symbol.
    private func warning(_ text: String, symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 10.5, weight: .medium))
            Text(text)
        }
        .foregroundStyle(Theme.Palette.warning)
        .help(text)
    }

    /// Row action; a download shows the demo `.ring` ("48% · 12s") with a cancel button on hover.
    @ViewBuilder
    var tableAction: some View {
        if installState == .downloading {
            HStack(spacing: 7) {
                DownloadRing(fraction: progress)
                Text(downloadLabel)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .contentTransition(.numericText())
                if isHovered {
                    Button("Cancel", systemImage: "xmark", action: actions.cancel)
                        .labelStyle(.iconOnly)
                        .buttonStyle(IconButtonStyle())
                        .help("Cancel download")
                }
            }
        } else {
            action
        }
    }

    private var downloadLabel: String {
        guard let progress else { return String(localized: "Downloading") }
        let percent = progress.formatted(.percent.precision(.fractionLength(0)))
        return downloadETA.map { "\(percent) · \($0)" } ?? percent
    }
}

/// Demo `.ring`: 18 pt track with the accent arc, starting at 12 o'clock.
private struct DownloadRing: View {
    let fraction: Double?

    var body: some View {
        ZStack {
            Circle().stroke(Theme.Palette.hairlineStrong, lineWidth: 2.25)
            Circle()
                .trim(from: 0, to: fraction ?? 0.15)
                .stroke(Theme.Palette.brand, style: StrokeStyle(lineWidth: 2.25, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 14, height: 14)
        .frame(width: 18, height: 18)
        .opacity(fraction == nil ? 0.6 : 1)
        .animation(.easeOut(duration: 0.2), value: fraction)
    }
}
