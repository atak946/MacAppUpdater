import AppUpdaterCore
import SwiftUI

/// Update status of one app on the Applications page (demo `.st.<status>`).
enum AppListStatus: Equatable {
    case update, security, managed, upToDate, failed, unknown, ignored, appStore, notChecked

    var title: String {
        switch self {
        case .update: String(localized: "Update available")
        case .security: String(localized: "Security update")
        case .managed: String(localized: "Managed")
        case .upToDate: String(localized: "Up to date")
        case .failed: String(localized: "Check failed")
        case .unknown: String(localized: "Unknown")
        case .ignored: String(localized: "Ignored")
        case .appStore: String(localized: "App Store")
        case .notChecked: String(localized: "Not checked")
        }
    }

    var symbol: String {
        switch self {
        case .update: "arrow.down.circle"
        case .security: "xmark.shield"
        case .managed: "arrow.triangle.2.circlepath"
        case .upToDate: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        case .unknown: "questionmark.circle"
        case .ignored: "eye.slash"
        case .appStore: "bag"
        case .notChecked: "clock"
        }
    }

    /// Glyph color (`--c`).
    var tint: Color {
        switch self {
        case .update: Theme.Palette.brand
        case .security: Theme.Palette.danger
        case .upToDate: Theme.Palette.success
        case .failed: Theme.Palette.warning
        case .managed, .appStore: Theme.Palette.textSecondary
        case .unknown, .ignored, .notChecked: Theme.Palette.textTertiary
        }
    }

    /// Label color.
    var labelTint: Color {
        switch self {
        case .update: Theme.Palette.textPrimary
        case .security: Theme.Palette.danger
        case .failed: Theme.Palette.warning
        case .unknown, .ignored, .notChecked: Theme.Palette.textTertiary
        case .managed, .upToDate, .appStore: Theme.Palette.textSecondary
        }
    }

    /// Status sort order: updates first, then problems, unknown, current and finally ignored apps.
    var rank: Int {
        switch self {
        case .update, .security, .managed: 0
        case .failed: 1
        case .unknown, .notChecked: 2
        case .appStore, .upToDate: 3
        case .ignored: 4
        }
    }
}

/// Status filter of the Applications list (`.fseg`).
enum AppListFilter: String, CaseIterable, Identifiable, Hashable {
    case all, updates, upToDate, issues

    var id: Self { self }

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .updates: String(localized: "Updates")
        case .upToDate: String(localized: "Up to date")
        case .issues: String(localized: "Issues")
        }
    }
}

/// Sort order of the Applications list.
enum AppListSort: String, CaseIterable, Identifiable {
    case name, status, source

    var id: Self { self }

    var title: String {
        switch self {
        case .name: String(localized: "Name")
        case .status: String(localized: "Status")
        case .source: String(localized: "Source")
        }
    }
}

extension UpdatesViewModel {
    /// Whether the app is open right now (the uninstall sheet offers to quit it first).
    func isAppOpen(_ app: InstalledApp) async -> Bool {
        await services.runningApps.isRunning(bundleIdentifier: app.bundleIdentifier)
    }

    func listStatus(for app: InstalledApp) -> AppListStatus {
        if exclusions.isIgnored(app.bundleIdentifier) { return .ignored }
        if let update = update(for: app) {
            if vendorManagement(for: app) != nil { return .managed }
            return update.securityInfo != nil ? .security : .update
        }
        if vendorManagement(for: app) != nil { return .managed }
        guard let result = checkResult(for: app) else { return app.isFromAppStore ? .appStore : .notChecked }
        if result.isUpToDate { return app.isFromAppStore ? .appStore : .upToDate }
        return result.errors.isEmpty ? .unknown : .failed
    }

    /// Second line of the status cell: the updater, the organization lock or the update source.
    func listStatusSubtitle(for app: InstalledApp) -> String {
        if exclusions.isIgnored(app.bundleIdentifier), isIgnoreLocked(app.bundleIdentifier) {
            return String(localized: "By your organization")
        }
        if let management = vendorManagement(for: app) { return management.updaterName }
        if let source = listSource(of: app) { return source.displayName }
        if checkResult(for: app) == nil { return app.isFromAppStore ? String(localized: "App Store") : "" }
        return String(localized: "No update source")
    }

    /// Where updates for the app come from, if any source knows it.
    func listSource(of app: InstalledApp) -> UpdateSourceKind? {
        update(for: app)?.source ?? checkResult(for: app)?.matchedSource
    }

    /// The new version shown in the version column; nil when there is none or it is ignored.
    func listNewVersion(for app: InstalledApp) -> String? {
        exclusions.isIgnored(app.bundleIdentifier) ? nil : update(for: app)?.newVersion
    }

    func listMatches(_ app: InstalledApp, filter: AppListFilter) -> Bool {
        switch filter {
        case .all:
            return true
        case .updates:
            return listNewVersion(for: app) != nil
        case .upToDate:
            let status = listStatus(for: app)
            return status == .upToDate || status == .appStore
        case .issues:
            let failed = !(checkResult(for: app)?.errors.isEmpty ?? true)
            return failed || !warnings(for: app).isEmpty
        }
    }

    func listOrders(_ lhs: InstalledApp, before rhs: InstalledApp, by sort: AppListSort) -> Bool {
        switch sort {
        case .name:
            break
        case .status:
            let (left, right) = (listStatus(for: lhs).rank, listStatus(for: rhs).rank)
            if left != right { return left < right }
        case .source:
            // Apps without a source sort last.
            let left = listSource(of: lhs)?.displayName ?? "\u{FFFF}"
            let right = listSource(of: rhs)?.displayName ?? "\u{FFFF}"
            if left != right { return left.localizedStandardCompare(right) == .orderedAscending }
        }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
