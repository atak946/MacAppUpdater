import AppUpdaterCore
import SwiftUI

/// "Security" capsule for updates whose release notes mention security fixes; the tooltip lists CVEs.
struct SecurityUpdatePill: View {
    let info: SecurityUpdateInfo

    var body: some View {
        StatusPill(title: String(localized: "Security"), symbol: "lock.shield.fill", tint: Theme.Palette.danger)
            .help(helpText)
            .accessibilityLabel(helpText)
    }

    private var helpText: String {
        info.cveIDs.isEmpty
            ? String(localized: "The release notes mention security fixes")
            : String(localized: "Security fixes: \(info.cveIDs.joined(separator: ", "))")
    }
}

/// Everything a row can trigger; built from the view model in one place.
struct UpdateRowActions {
    let install: () -> Void
    let reveal: () -> Void
    let openDownloadPage: () -> Void
    let skipVersion: () -> Void
    let ignoreApp: () -> Void
    let cancel: () -> Void
    /// Installs despite a compatibility warning (after the user confirmed).
    let installAnyway: () -> Void
    /// Nil when no backup of the previous version exists.
    let revert: (() -> Void)?
    let releaseNotesLoader: any ReleaseNotesLoading
    /// Current "stay on" prefix, e.g. "5".
    let ceiling: String?
    let setCeiling: (String?) -> Void

    @MainActor
    init(update: AvailableUpdate, viewModel: UpdatesViewModel) {
        install = { Task { await viewModel.install(update) } }
        installAnyway = { Task { await viewModel.install(update, ignoringCompatibility: true) } }
        cancel = { viewModel.cancelInstall(update) }
        revert = viewModel.backup(for: update.app).map { _ in
            { Task { await viewModel.revertToPreviousVersion(update.app) } }
        }
        releaseNotesLoader = viewModel.releaseNotesLoader
        reveal = { viewModel.revealInFinder(update) }
        openDownloadPage = { viewModel.openDownloadPage(update) }
        skipVersion = { viewModel.skipVersion(of: update) }
        ignoreApp = { viewModel.ignore(update.app) }
        ceiling = viewModel.exclusions.ceiling(for: update.app.bundleIdentifier)
        setCeiling = { viewModel.setCeiling($0, for: update.app) }
    }
}

extension UpdateRowView {
    /// Row fed entirely from the view model (updates list and menu bar).
    @MainActor
    init(update: AvailableUpdate, viewModel: UpdatesViewModel) {
        self.init(
            update: update,
            icon: viewModel.icon(for: update.app),
            installState: viewModel.installState(for: update),
            progress: viewModel.progress(for: update),
            downloadStatus: viewModel.downloadStatus(for: update),
            downloadSize: viewModel.downloadSizeText(for: update),
            compatibilityWarning: viewModel.compatibilityWarning(for: update),
            confirmationWarning: viewModel.installConfirmationWarning(for: update),
            installMethod: viewModel.resolvedInstallMethod(for: update),
            opensVendorPage: viewModel.opensVendorUpdater(update),
            autoInstallHint: viewModel.autoInstallHint(for: update),
            releaseDateLabel: viewModel.releaseDateLabel(for: update),
            isIgnoreLocked: viewModel.isIgnoreLocked(update.app.bundleIdentifier),
            attentionReason: viewModel.attentionReason(for: update),
            attentionSymbol: viewModel.attentionSymbol(for: update),
            relativeDate: viewModel.relativeReleaseLabel(for: update),
            downloadETA: viewModel.downloadETA(for: update),
            actions: UpdateRowActions(update: update, viewModel: viewModel)
        )
    }
}

extension UpdateRowView {
    func tableStyle() -> UpdateRowView {
        var copy = self
        copy.isTableStyle = true
        return copy
    }

    /// Only the install action as a primary button; `title` replaces a plain "Update".
    func tableActionOnly(title: String? = nil, fillsWidth: Bool = false) -> UpdateRowView {
        var copy = self
        copy.isActionOnly = true
        copy.primaryTitle = title
        copy.fillsWidth = fillsWidth
        return copy
    }
}

/// "131.0.3 → 132.0.1" style new version: the part shared with the old version stays muted,
/// the part that changed is set in the label color and semibold, so the size of the jump reads at a glance.
struct VersionDiffText: View {
    let old: String
    let new: String
    var tint: Color = Theme.Palette.textPrimary

    var body: some View {
        let split = Self.sharedPrefixLength(old, new)
        let prefix = String(new.prefix(split))
        let changed = String(new.dropFirst(split))
        (Text(prefix).foregroundStyle(Theme.Palette.textSecondary)
            + Text(changed.isEmpty ? "" : changed).fontWeight(.semibold).foregroundStyle(tint))
            .accessibilityLabel(Text(new))
    }

    /// Length of the common prefix, cut back to the last separator so "3.5.6 → 3.5.10" highlights "10", not "0".
    static func sharedPrefixLength(_ old: String, _ new: String) -> Int {
        let common = zip(old, new).prefix { $0 == $1 }.count
        guard common < new.count else { return 0 }
        let head = new.prefix(common)
        guard let lastSeparator = head.lastIndex(where: { $0 == "." || $0 == "-" || $0 == "_" || $0 == " " }) else { return 0 }
        return head.distance(from: head.startIndex, to: lastSeparator) + 1
    }
}
