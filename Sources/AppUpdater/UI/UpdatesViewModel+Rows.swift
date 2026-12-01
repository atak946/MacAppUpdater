import AppKit
import AppUpdaterCore
import Foundation

/// Display helpers for the Updates page rows and inspector.
extension UpdatesViewModel {
    /// Why an update can't simply install on its own, in one short line; nil when it can.
    func attentionReason(for update: AvailableUpdate) -> String? {
        if let warning = compatibilityWarning(for: update) {
            if case .updateRequiresNewerMacOS(let required) = warning.kind {
                return String(localized: "Needs macOS \(required) or later")
            }
            return String(localized: "Not compatible with this Mac")
        }
        if opensVendorUpdater(update) {
            return String(localized: "The vendor's own updater installs this one")
        }
        switch resolvedInstallMethod(for: update) {
        case .vendorManaged(let management):
            return String(localized: "\(management.updaterName) manages updates for this app")
        case .standard(.appStore):
            return String(localized: "Updated through the App Store")
        case .standard(.installerPackage):
            return helperStatus == .enabled ? nil : String(localized: "Needs your admin password")
        case .standard(.manualDownload):
            return String(localized: "Download from the vendor's site")
        case .standard(.automatic), .standard(.detectedAfterDownload):
            return nil
        }
    }

    /// SF Symbol shown before the attention reason (demo `.name small.warn svg`).
    func attentionSymbol(for update: AvailableUpdate) -> String {
        if compatibilityWarning(for: update) != nil { return "exclamationmark.triangle" }
        switch resolvedInstallMethod(for: update) {
        case .standard(.installerPackage): return "lock"
        case .standard(.appStore): return "bag"
        case .vendorManaged: return "arrow.triangle.2.circlepath"
        default: return "safari"
        }
    }

    func isRunning(_ app: InstalledApp) async -> Bool {
        await services.runningApps.isRunning(bundleIdentifier: app.bundleIdentifier)
    }

    /// When the release came out (or was first seen), as "2 days ago" / "yesterday".
    func relativeReleaseLabel(for update: AvailableUpdate, now: Date = .now) -> String? {
        guard let release = releaseDates[update.id] ?? ReleaseDate.resolve(for: update, firstSeen: nil) else {
            return nil
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(for: min(release.date, now), relativeTo: now)
    }

    /// Inspector "Released": "Today at 09:12", "Nov 27, 2026".
    func releasedFactLabel(for update: AvailableUpdate) -> String? {
        guard let release = releaseDates[update.id] ?? ReleaseDate.resolve(for: update, firstSeen: nil) else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.doesRelativeDateFormatting = true
        formatter.dateStyle = .medium
        formatter.timeStyle = Calendar.current.isDateInToday(release.date) || Calendar.current.isDateInYesterday(release.date)
            ? .short : .none
        return formatter.string(from: release.date)
    }

    /// Who installs it: the vendor tool that owns the app, else the update source ("Sparkle").
    func updaterName(for update: AvailableUpdate) -> String {
        if case .vendorManaged(let management) = resolvedInstallMethod(for: update) { return management.updaterName }
        return update.source.displayName
    }

    /// Time left of a running download in the compact form of the demo ring ("12s", "2m").
    func downloadETA(for update: AvailableUpdate, now: Date = .now) -> String? {
        guard installState(for: update) == .downloading,
              let report = downloadProgress[update.id], report.receivedBytes > 0,
              let start = downloadStarts[update.id],
              let expected = report.expectedBytes ?? downloadSizes[update.id], expected > report.receivedBytes
        else { return nil }
        let elapsed = now.timeIntervalSince(start)
        guard elapsed >= 1 else { return nil }
        let seconds = Double(expected - report.receivedBytes) / (Double(report.receivedBytes) / elapsed)
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute] : (seconds >= 60 ? [.minute] : [.second])
        formatter.maximumUnitCount = 1
        return formatter.string(from: max(1, seconds.rounded()))
    }

    /// Total download size of `updates`, or nil when no size is known.
    func totalDownloadSize(_ updates: [AvailableUpdate]) -> String? {
        let sizes = updates.compactMap { downloadSizes[$0.id] }
        return sizes.isEmpty ? nil : DownloadStatus.bytes(sizes.reduce(0, +))
    }
}
