import AppKit
import AppUpdaterCore
import SwiftUI

/// Install button, its titles and the context menu, shared by every row layout.
extension UpdateRowView {
    @ViewBuilder
    var action: some View {
        switch installState {
        case .pending:
            // One primary action per page (the header); rows stay quiet, the security callout speaks up.
            if isActionOnly {
                Button(action: requestInstall) {
                    Text(actionOnlyTitle).frame(maxWidth: fillsWidth ? .infinity : nil)
                }
                .buttonStyle(.primary)
                .help(pendingHelp)
            } else {
                Button(pendingTitle, action: requestInstall)
                    .buttonStyle(.secondary)
                    .controlSize(.small)
                    .help(pendingHelp)
            }
        case .downloading:
            Button("Cancel", systemImage: "xmark.circle.fill", action: actions.cancel)
                .labelStyle(.iconOnly)
                .buttonStyle(IconButtonStyle())
                .help("Cancel download")
        case .installing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(Theme.Palette.brand)
                StatusPill(title: String(localized: "Installing"), tint: Theme.Palette.brand)
            }
        case .installed:
            StatusPill(title: String(localized: "Updated"), symbol: "checkmark.circle.fill", tint: Theme.Palette.success)
                .help("Updated to \(update.newVersion)")
                .transition(.scale(scale: 0.8).combined(with: .opacity))
        case .needsManualAction(let message):
            Button(action: actions.openDownloadPage) {
                Label("Manual", systemImage: "hand.point.up.left.fill")
            }
            .buttonStyle(.secondary(tint: Theme.Palette.info))
            .controlSize(.small)
            .help("\(message)\nClick to open the download page.")
        case .failed(let message):
            HStack(spacing: 2) {
                Button(action: requestInstall) {
                    Label("Retry", systemImage: "exclamationmark.triangle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Theme.Palette.warning)
                }
                .buttonStyle(IconButtonStyle())
                .help(message == UpdatesViewModel.notarizationUnconfirmedMessage
                    ? LocalizedStringKey("\(message)\nClick to try again once you're online.")
                    : LocalizedStringKey("\(message)\nClick to retry."))
                Button(action: actions.openDownloadPage) {
                    Label("Download manually", systemImage: "safari")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(IconButtonStyle())
                .help("Automatic update failed. Download it manually from the website.")
            }
        }
    }

    /// Incompatible updates and changed download hosts ask first; everything else installs right away.
    func requestInstall() {
        if confirmationWarning != nil, installMethod.vendorManagement == nil, !opensVendorPage {
            isConfirmingInstall = true
        } else {
            actions.install()
        }
    }

    /// `primaryTitle` replaces the plain "Update"; other install paths keep their own wording.
    var actionOnlyTitle: String {
        guard let primaryTitle, !opensVendorPage else { return pendingTitle }
        switch installMethod {
        case .standard(.automatic), .standard(.detectedAfterDownload): return primaryTitle
        default: return pendingTitle
        }
    }

    var pendingTitle: String {
        if opensVendorPage { return String(localized: "Open…") }
        switch installMethod {
        // Short like the demo's row buttons; the updater's name is in the help text and the subtitle.
        case .vendorManaged: return String(localized: "Open…")
        case .standard(.automatic): return String(localized: "Update")
        case .standard(.appStore): return String(localized: "Open")
        case .standard(.installerPackage): return String(localized: "Install…")
        case .standard(.manualDownload): return String(localized: "Open…")
        case .standard(.detectedAfterDownload): return String(localized: "Update")
        }
    }

    var pendingHelp: String {
        if opensVendorPage { return String(localized: "Updated by the vendor's own updater — opens the download page") }
        switch installMethod {
        case .vendorManaged(let management): return String(localized: "\(management.updaterName) manages updates for this app")
        case .standard(.automatic): return String(localized: "Download, verify and replace automatically")
        case .standard(.appStore): return String(localized: "Opens the App Store updates page")
        case .standard(.installerPackage): return String(localized: "Downloads the installer package and opens it — admin password required")
        case .standard(.manualDownload): return String(localized: "This download format can't be installed automatically — opens the vendor's page")
        case .standard(.detectedAfterDownload): return String(localized: "Downloads and checks the file; installs it if it is a disk image, zip or installer package, otherwise opens the vendor's page")
        }
    }

    @ViewBuilder
    var contextMenu: some View {
        Button("Download Manually…", systemImage: "safari", action: actions.openDownloadPage)
        if update.releaseNotes != nil {
            Button("What's New…", systemImage: "doc.text.magnifyingglass") { showsNotes = true }
        }
        if let notes = update.releaseNotesURL {
            Button("Release Notes", systemImage: "doc.text") { NSWorkspace.shared.open(notes) }
        }
        Button("Show in Finder", systemImage: "folder", action: actions.reveal)
        if actions.revert != nil {
            Button("Revert to Previous Version", systemImage: "arrow.uturn.backward") { isConfirmingRevert = true }
        }
        Divider()
        Button("Skip Version \(update.newVersion)", systemImage: "forward.end", action: actions.skipVersion)
        VersionCeilingMenu(
            version: update.app.shortVersion, current: actions.ceiling, onSelect: actions.setCeiling
        )
        if !isIgnoreLocked {
            Button("Ignore \(update.app.name)", systemImage: "eye.slash", action: actions.ignoreApp)
        }
    }
}
