import AppKit
import AppUpdaterCore
import SwiftUI

/// `.ub`: the app's update state as a small card with its action (Update Now ⌘U / Manually…).
struct UpdateBanner: View {
    let app: InstalledApp
    let viewModel: UpdatesViewModel

    @State private var isConfirmingInstall = false

    private struct Style {
        let symbol: String
        let tint: Color
        /// Card fill / hairline; nil is the plain card.
        let fill: Color?
        let line: Color?
    }

    var body: some View {
        let style = self.style
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: style.symbol)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(style.tint)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .contentTransition(.opacity)
                    Text(message)
                        .font(.system(size: 11.5))
                        .lineSpacing(1.5)
                        .foregroundStyle(isWarning ? Theme.Palette.warning : Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 0)
            }
            if installState == .downloading, let update {
                DownloadProgressBar(status: viewModel.downloadStatus(for: update), style: .large)
                    .padding(.top, 10)
                    .padding(.leading, 26)
            }
            buttons
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(style.fill ?? Theme.Palette.card))
        .overlay(shape.strokeBorder(style.line ?? Theme.Palette.hairlineStrong, lineWidth: 0.5))
        .animation(Theme.Motion.content, value: installState == .downloading)
        .padding(.bottom, 14)
        .compatibilityConfirmation(warning: confirmationWarning, isPresented: $isConfirmingInstall) {
            if let update { Task { await viewModel.install(update, ignoringCompatibility: true) } }
        }
    }

    // MARK: State

    private var update: AvailableUpdate? { viewModel.update(for: app) }
    private var status: AppListStatus { viewModel.listStatus(for: app) }
    private var installState: UpdatesViewModel.InstallState {
        update.map(viewModel.installState(for:)) ?? .pending
    }

    private var isWarning: Bool { status == .failed || installState.isFailure }

    private var confirmationWarning: AppWarning? {
        update.flatMap(viewModel.installConfirmationWarning(for:))
    }

    private var style: Style {
        if update != nil, status != .ignored, status != .managed {
            switch installState {
            case .installed:
                return Style(symbol: "checkmark.circle", tint: Theme.Palette.success, fill: nil, line: nil)
            case .failed:
                return amber
            default:
                return status == .security
                    ? Style(symbol: "xmark.shield", tint: Theme.Palette.danger, fill: Theme.Palette.dangerFill, line: Theme.Palette.dangerLine)
                    : Style(symbol: "arrow.down.circle", tint: Theme.Palette.brand,
                            fill: Theme.Palette.selectionFill, line: Theme.Palette.brand.opacity(0.26))
            }
        }
        switch status {
        case .failed: return amber
        case .upToDate: return Style(symbol: "checkmark.circle", tint: Theme.Palette.success, fill: nil, line: nil)
        default: return Style(symbol: status.symbol, tint: status.tint, fill: nil, line: nil)
        }
    }

    private var amber: Style {
        Style(symbol: "exclamationmark.triangle", tint: Theme.Palette.warning,
              fill: Theme.Palette.warning.opacity(0.07), line: Theme.Palette.warning.opacity(0.26))
    }

    // MARK: Buttons

    @ViewBuilder
    private var buttons: some View {
        let content = buttonRow
        if hasButtons {
            HStack(spacing: 6) { content }
                .controlSize(.small)
                .padding(.top, 10)
                .padding(.leading, 26)
        }
    }

    private var hasButtons: Bool {
        if status == .managed { return viewModel.vendorManagement(for: app) != nil }
        if update != nil, status != .ignored { return installState != .installing && installState != .installed }
        switch status {
        case .appStore, .failed, .upToDate, .unknown: return true
        default: return false
        }
    }

    @ViewBuilder
    private var buttonRow: some View {
        if let management = viewModel.vendorManagement(for: app), status == .managed {
            Button("Open \(management.updaterName)") { viewModel.openVendorUpdater(management) }
                .buttonStyle(.primary)
        } else if let update, status != .ignored {
            updateButtons(update)
        } else {
            noUpdateButtons
        }
    }

    @ViewBuilder
    private func updateButtons(_ update: AvailableUpdate) -> some View {
        switch installState {
        case .pending, .failed:
            Button { requestInstall(update) } label: {
                HStack(spacing: 6) {
                    Text(primaryTitle(for: update))
                    if installState == .pending { ToolbarKeyCap(keys: "⌘U", isOnAccent: true) }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary(tint: installState.isFailure ? Theme.Palette.warning : Theme.Palette.brand))
            .keyboardShortcut("u", modifiers: .command)
            Button("Manually…") { viewModel.openDownloadPage(update) }
                .buttonStyle(.secondary)
                .help("Open the download page in your browser")
        case .downloading:
            Button("Cancel") { viewModel.cancelInstall(update) }
                .buttonStyle(.secondary)
        case .needsManualAction:
            Button("Open Download Page") { viewModel.openDownloadPage(update) }
                .buttonStyle(.primary)
        case .installing, .installed:
            EmptyView()
        }
    }

    @ViewBuilder
    private var noUpdateButtons: some View {
        switch status {
        case .appStore:
            Button("Open App Store") { openAppStore() }
                .buttonStyle(.secondary)
        case .failed:
            Button("Search the Web…") { viewModel.searchWebForUpdate(app) }
                .buttonStyle(.secondary)
            Button("Check Again") { Task { await viewModel.refresh() } }
                .buttonStyle(.secondary)
                .disabled(viewModel.isBusy)
        case .upToDate, .unknown:
            Button("Search the Web…") { viewModel.searchWebForUpdate(app) }
                .buttonStyle(.secondary)
        default:
            EmptyView()
        }
    }

    private func openAppStore() {
        guard let url = URL(string: "macappstore://showUpdatesPage") else { return }
        NSWorkspace.shared.open(url)
    }

    private func requestInstall(_ update: AvailableUpdate) {
        let isVendorRouted = viewModel.opensVendorUpdater(update) || viewModel.vendorManagement(for: app) != nil
        if confirmationWarning != nil, !isVendorRouted {
            isConfirmingInstall = true
        } else {
            Task { await viewModel.install(update) }
        }
    }

    private func primaryTitle(for update: AvailableUpdate) -> String {
        if viewModel.opensVendorUpdater(update) { return String(localized: "Open Download Page") }
        switch viewModel.resolvedInstallMethod(for: update) {
        case .vendorManaged(let management): return String(localized: "Open \(management.updaterName)")
        case .standard(.automatic), .standard(.detectedAfterDownload):
            if installState == .pending { return String(localized: "Update Now") }
            if installState == .failed(UpdatesViewModel.notarizationUnconfirmedMessage) {
                return String(localized: "Try Again Online")
            }
            return String(localized: "Retry")
        case .standard(.appStore): return String(localized: "Open App Store")
        case .standard(.installerPackage): return String(localized: "Download & Install…")
        case .standard(.manualDownload): return String(localized: "Open Download Page")
        }
    }

    // MARK: Copy

    private var title: String {
        if status == .ignored { return String(localized: "Updates ignored") }
        if let management = viewModel.vendorManagement(for: app), status == .managed {
            return String(localized: "Managed by \(management.updaterName)")
        }
        guard let update else {
            switch status {
            case .upToDate: return String(localized: "You're on the latest version")
            case .appStore: return String(localized: "Managed by the App Store")
            case .notChecked: return String(localized: "Not checked yet")
            default: return String(localized: "No update found")
            }
        }
        switch installState {
        case .pending: return String(localized: "Version \(update.newVersion) available")
        case .downloading: return String(localized: "Downloading \(update.newVersion)…")
        case .installing: return String(localized: "Installing \(update.newVersion)…")
        case .installed: return String(localized: "Updated to \(update.newVersion)")
        case .needsManualAction: return String(localized: "Finish the update manually")
        case .failed: return String(localized: "Update failed")
        }
    }

    private var message: String {
        if status == .ignored { return String(localized: "This app is excluded from update checks.") }
        if let management = viewModel.vendorManagement(for: app), status == .managed {
            guard let update else { return String(localized: "\(management.updaterName) manages updates for this app.") }
            return String(localized: "\(app.shortVersion) → \(update.newVersion) is available. \(management.updaterName) installs it — App Updater won't.")
        }
        guard let update else { return noUpdateMessage }
        switch installState {
        case .needsManualAction(let text), .failed(let text): return text
        case .installing:
            return String(localized: "Verifying signature and installing — large apps can take a few minutes")
        default:
            return pendingMessage(for: update)
        }
    }

    private func pendingMessage(for update: AvailableUpdate) -> String {
        let delta = String(localized: "\(app.shortVersion) → \(update.newVersion) via \(update.source.displayName)")
        if viewModel.opensVendorUpdater(update) {
            return String(localized: "\(delta). Updated by the vendor's own updater — open the app or the download page.")
        }
        if let warning = viewModel.compatibilityWarning(for: update) {
            return String(localized: "\(delta). \(warning.title).")
        }
        if let cve = update.securityInfo?.cveIDs.first {
            let fixes = String(localized: "Fixes \(cve)")
            return viewModel.downloadSizeText(for: update).map { String(localized: "\(fixes) · \($0) download") } ?? fixes
        }
        return viewModel.downloadSizeText(for: update).map { String(localized: "\(delta) · \($0) download") } ?? delta
    }

    private var noUpdateMessage: String {
        switch status {
        case .upToDate:
            let source = viewModel.listSource(of: app)?.displayName ?? String(localized: "its update source")
            return String(localized: "Checked via \(source).")
        case .appStore:
            return String(localized: "\(app.name) updates through the App Store.")
        case .failed:
            let errors = viewModel.checkResult(for: app)?.errors.joined(separator: "; ") ?? ""
            return String(localized: "The update check failed: \(errors)")
        case .notChecked:
            return String(localized: "Run a check to see whether a newer version exists.")
        default:
            return String(localized: "No known update source for this app.")
        }
    }
}
