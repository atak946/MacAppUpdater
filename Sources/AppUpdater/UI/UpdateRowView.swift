import AppKit
import AppUpdaterCore
import SwiftUI

/// One app in the updates list: icon, name, version delta, source badge and action.
struct UpdateRowView: View {
    let update: AvailableUpdate
    let icon: NSImage
    let installState: UpdatesViewModel.InstallState
    var progress: Double?
    /// Amount, percent, speed and time left while downloading.
    var downloadStatus: DownloadStatus?
    /// "1.5 GB" before downloading, when the server reported it.
    var downloadSize: String?
    /// Set when the update needs a newer macOS (shown as a badge).
    var compatibilityWarning: AppWarning?
    /// Asked before installing: incompatible macOS or a changed download host.
    var confirmationWarning: AppWarning?
    /// How the primary button installs (vendor updater, App Store, in place, .pkg).
    var installMethod: ResolvedInstallMethod
    /// Vendor feed with its own updater (Chrome): the button opens the vendor page.
    var opensVendorPage = false
    /// "Auto-installs in N days" while the soak period runs.
    var autoInstallHint: String?
    /// "Released …" / "First seen …".
    var releaseDateLabel: String?
    var isIgnoreLocked = false
    /// Single-line columns (Updates page) instead of the stacked card (menu bar, Overview).
    var isTableStyle = false
    /// Why this one needs the user ("Needs your admin password"); shown in the table subline.
    var attentionReason: String?
    /// SF Symbol before `attentionReason` in the table subline.
    var attentionSymbol: String?
    /// "2 days ago" in the table subline.
    var relativeDate: String?
    /// "12s" next to the download ring.
    var downloadETA: String?
    /// Only the action (security callout, inspector), as the primary button.
    var isActionOnly = false
    /// Title for the plain in-place install when shown alone ("Update Now", "Update Chrome").
    var primaryTitle: String?
    /// The action-only button stretches to the available width (inspector footer).
    var fillsWidth = false
    let actions: UpdateRowActions

    @State var isHovered = false
    @State var showsNotes = false
    @State var isConfirmingInstall = false
    @State var isConfirmingRevert = false

    private func titleLine(showsSource: Bool, showsPills: Bool) -> some View {
        HStack(spacing: 6) {
            Text(update.app.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            if showsSource {
                SourceBadge(source: update.source)
            }
            if showsPills, let securityInfo = update.securityInfo {
                SecurityUpdatePill(info: securityInfo)
            }
            if showsPills, let compatibilityWarning {
                WarningBadge(warnings: [compatibilityWarning])
            }
        }
    }

    var body: some View {
        Group {
            if isActionOnly {
                tableAction
            } else if isTableStyle {
                tableLayout
            } else {
                cardLayout
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.content, value: installState)
        .contextMenu { contextMenu }
        .popover(isPresented: $showsNotes, arrowEdge: .trailing) {
            ReleaseNotesView(notes: update.releaseNotes, loader: actions.releaseNotesLoader)
                .frame(width: 420, height: 360)
        }
        .compatibilityConfirmation(
            warning: confirmationWarning, isPresented: $isConfirmingInstall, onConfirm: actions.installAnyway
        )
        .revertConfirmation(
            appName: update.app.name, isPresented: $isConfirmingRevert, onConfirm: actions.revert ?? {}
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(update.app.name), \(update.app.shortVersion) to \(update.newVersion)")
    }

    private var cardLayout: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 40, height: 40)
                .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                .shadow(color: Theme.Palette.brand.opacity(isHovered ? 0.35 : 0), radius: 10)
                .opacity(installState == .installed ? 0.55 : 1)
                .saturation(installState == .installed ? 0.6 : 1)

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                // In the narrow menu bar panel the badges don't all fit: the source badge goes first,
                // then the rest, so the fixed-size badges never push the row out of its card.
                ViewThatFits(in: .horizontal) {
                    titleLine(showsSource: true, showsPills: true)
                    titleLine(showsSource: false, showsPills: true)
                    titleLine(showsSource: false, showsPills: false)
                }
                versionLine
                statusLine
            }
            .layoutPriority(1)

            Spacer(minLength: 4)
            if update.releaseNotes != nil {
                notesButton
            }
            // Buttons keep their natural width; the name and version column truncates instead.
            // In the narrow menu bar panel a compressed button wrapped its title one letter per line.
            action.fixedSize()
        }
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, Theme.Spacing.s)
        .background(
            // Soft brand bloom behind the icon on hover, on top of the standard highlight.
            RadialGradient(
                colors: [Theme.Palette.brand.opacity(isHovered ? 0.14 : 0), .clear],
                center: .leading, startRadius: 0, endRadius: 180
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous))
            .animation(Theme.Motion.hover, value: isHovered)
        )
        .hoverHighlight(isHovered)
    }

    /// Old version muted, new version in a glowing brand-gradient capsule (green once installed).
    /// Where the row is narrow (menu bar panel) the size, then the old version, are left out
    /// rather than both versions being clipped to "1…3 → …".
    private var versionLine: some View {
        ViewThatFits(in: .horizontal) {
            versionRow(showsOldVersion: true, showsSize: true)
            versionRow(showsOldVersion: true, showsSize: false)
            versionRow(showsOldVersion: false, showsSize: false)
        }
    }

    private func versionRow(showsOldVersion: Bool, showsSize: Bool) -> some View {
        HStack(spacing: 5) {
            if showsOldVersion {
                Text(update.app.shortVersion)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .truncationMode(.middle)
                Image(systemName: "arrow.right")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            VersionDiffText(old: update.app.shortVersion, new: update.newVersion, tint: newVersionTint)
                .truncationMode(.middle)
                // The new version is the point of the row: never clipped, the old one gives way.
                .fixedSize()
            // Whole or not at all: a clipped size ("3" of "378,8 MB") reads as a wrong number.
            if showsSize, let downloadSize, installState == .pending {
                Text(downloadSize)
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .help("Download size")
            }
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .lineLimit(1)
    }

    private var newVersionTint: Color {
        installState == .installed ? Theme.Palette.success : Theme.Palette.textPrimary
    }

    /// Download detail or the failure reason replace the policy line while they apply.
    @ViewBuilder
    private var statusLine: some View {
        switch installState {
        case .downloading:
            DownloadProgressBar(status: downloadStatus)
                .frame(minWidth: 220, maxWidth: 420)
                .padding(.top, 2)
        case .installing:
            Text("Verifying signature and installing — large apps can take a few minutes")
                .font(.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(Theme.Palette.warning)
                .lineLimit(2)
                .textSelection(.enabled)
                .help(message)
        default:
            policyLine
        }
    }

    @ViewBuilder
    private var policyLine: some View {
        if autoInstallHint != nil || releaseDateLabel != nil {
            HStack(spacing: 8) {
                if let autoInstallHint {
                    Label(autoInstallHint, systemImage: "clock.badge.checkmark")
                }
                if let releaseDateLabel {
                    Text(releaseDateLabel).foregroundStyle(Theme.Palette.textTertiary)
                }
            }
            .font(.caption)
            .foregroundStyle(Theme.Palette.textSecondary)
            .lineLimit(1)
        }
    }

    private var notesButton: some View {
        Button { showsNotes.toggle() } label: {
            Label("Release Notes", systemImage: "doc.text").labelStyle(.iconOnly)
        }
        .buttonStyle(IconButtonStyle())
        .help("What's new in \(update.newVersion)")
    }
}
