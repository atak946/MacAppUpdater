import AppKit
import AppUpdaterCore
import Foundation

/// What the History page can do with an entry. Every closure has a harmless default, so the page
/// also works with entries alone (previews).
@MainActor
struct HistoryPageActions {
    /// Bundle of the installed app, for its icon.
    var appURL: (String) -> URL? = { _ in nil }
    /// Version installed right now, for "Installed now".
    var installedVersion: (String) -> String? = { _ in nil }
    /// Installs the update again (checks first when it is no longer offered).
    var retry: ((UpdateHistoryEntry) -> Void)?
    var isRetrying: (UpdateHistoryEntry) -> Bool = { _ in false }
    /// The offered update a rolled-back version can be skipped through.
    var skippableUpdate: (UpdateHistoryEntry) -> AvailableUpdate? = { _ in nil }
    var skip: (AvailableUpdate) -> Void = { _ in }
    /// Backup of the version an update replaced, while it is still kept.
    var backup: (UpdateHistoryEntry) -> AppBackup? = { _ in nil }
    var revert: (UpdateHistoryEntry) -> Void = { _ in }
    /// Opens an entry's release notes page; nil hides the release-notes button.
    var openReleaseNotes: ((URL) -> Void)?
    /// How long backups are kept, for "2.3.1 · until Dec 31".
    var backupRetention: TimeInterval = BackupRetentionPolicy.defaultMaxAge
    /// "Go to Updates" in the empty state.
    var goToUpdates: (() -> Void)?
}

extension UpdatesViewModel {
    /// History page actions backed by this model.
    func historyPageActions(goToUpdates: (() -> Void)? = nil) -> HistoryPageActions {
        HistoryPageActions(
            appURL: { [weak self] id in self?.historyAppURL(for: id) },
            installedVersion: { [weak self] id in self?.installedApp(id)?.shortVersion },
            retry: { [weak self] entry in self?.retryFromHistory(entry) },
            isRetrying: { [weak self] entry in
                guard let self, let update = pendingUpdate(for: entry.bundleID) else { return false }
                return installState(for: update).isBusy
            },
            skippableUpdate: { [weak self] entry in
                guard entry.outcome == .rolledBack, let update = self?.pendingUpdate(for: entry.bundleID) else { return nil }
                return update.newVersion == entry.fromVersion ? update : nil
            },
            skip: { [weak self] update in self?.skipVersion(of: update) },
            backup: { [weak self] entry in
                guard entry.outcome == .succeeded, let backup = self?.backups[entry.bundleID] else { return nil }
                return backup.version == entry.fromVersion ? backup : nil
            },
            revert: { [weak self] entry in
                guard let self, let app = installedApp(entry.bundleID) else { return }
                Task { await self.revertToPreviousVersion(app) }
            },
            openReleaseNotes: { [weak self] url in _ = self?.workspace.open(url) },
            backupRetention: BackupSettings.retention(in: .standard).maxAge,
            goToUpdates: goToUpdates
        )
    }

    private func installedApp(_ bundleID: String) -> InstalledApp? {
        installedApps.first { $0.bundleIdentifier == bundleID }
    }

    private func pendingUpdate(for bundleID: String) -> AvailableUpdate? {
        allUpdates.first { $0.app.bundleIdentifier == bundleID && installState(for: $0) != .installed }
    }

    /// The scanned bundle; outside the screenshot renderer also any copy Launch Services knows.
    private func historyAppURL(for bundleID: String) -> URL? {
        if let app = installedApp(bundleID) { return app.url }
        guard ScreenshotMode.outputDirectory() == nil else { return DemoIconOnlyApps.bundleURLs[bundleID] }
        return workspace.urlForApplication(withBundleIdentifier: bundleID)
    }

    /// Installs the still-offered update; checks again first when it isn't in the last results.
    private func retryFromHistory(_ entry: UpdateHistoryEntry) {
        Task {
            if pendingUpdate(for: entry.bundleID) == nil { _ = await refresh() }
            guard let update = pendingUpdate(for: entry.bundleID) else {
                logger.notice("No update to retry for \(entry.bundleID, privacy: .public)")
                actionError = String(localized: "\(entry.appName) has no update to install right now.")
                return
            }
            await install(update)
        }
    }
}
