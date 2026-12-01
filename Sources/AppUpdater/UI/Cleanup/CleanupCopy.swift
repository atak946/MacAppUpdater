import Foundation
import MaintenanceCore

/// Copy of the Cleanup page that follows the demo (docs/ideas/ui-redesign/pages/cleanup.html).
extension CleanupCategory {
    /// Display order inside the "Safe to remove" and "Review first" sections.
    static let displayOrder: [CleanupCategory] = [
        .xcodeDerivedData, .userCaches, .packageManagerCaches, .logs, .trash, .simulatorCaches,
        .deviceSupport, .oldInstallers, .largeOldFiles, .xcodeArchives, .claudeLeftovers,
        .updateBackups, .removedAppLeftovers,
    ]

    /// Where the category's items live.
    var location: String {
        switch self {
        case .xcodeDerivedData: "~/Library/Developer/Xcode/DerivedData"
        case .userCaches: "~/Library/Caches"
        case .packageManagerCaches: "~/Library/Caches · ~/.npm · ~/.gradle"
        case .logs: "~/Library/Logs"
        case .trash: "~/.Trash"
        case .simulatorCaches: "~/Library/Developer/CoreSimulator"
        case .deviceSupport: "~/Library/Developer/Xcode/iOS DeviceSupport"
        case .oldInstallers: "~/Downloads"
        case .largeOldFiles: String(localized: "Home folder, outside Library")
        case .xcodeArchives: "~/Library/Developer/Xcode/Archives"
        case .claudeLeftovers: "~/.local/share/claude · ~/Library/Application Support/Claude"
        case .updateBackups: "~/Library/Application Support/App Updater/Backups"
        case .removedAppLeftovers: String(localized: "~/Library (named after the app's bundle ID)")
        }
    }

    /// What changes once the items are gone.
    var afterRemoval: String {
        switch self {
        case .xcodeDerivedData: String(localized: "Xcode rebuilds products and indexes on the next build. The first build of each project takes longer.")
        case .userCaches: String(localized: "Apps rebuild what they need on next launch. Some may open a little slower once.")
        case .packageManagerCaches: String(localized: "Packages download again the next time a project or formula needs them.")
        case .logs: String(localized: "Old crash reports disappear. Apps keep writing new logs as usual.")
        case .trash: String(localized: "These are deleted for good — they cannot be put back.")
        case .simulatorCaches: String(localized: "Simulators boot a little slower once while caches rebuild.")
        case .deviceSupport: String(localized: "Debugging on a device running that iOS version re-copies its symbols first.")
        case .oldInstallers: String(localized: "You'll need to download an installer again to reinstall that app.")
        case .largeOldFiles: String(localized: "The file is gone from its folder; restore it from the Trash if you change your mind.")
        case .xcodeArchives: String(localized: "Crash reports from these builds can no longer be symbolicated.")
        case .claudeLeftovers: String(localized: "Cowork re-downloads its VM image on next use.")
        case .updateBackups: String(localized: "History can no longer roll these apps back.")
        case .removedAppLeftovers: String(localized: "A reinstalled app starts fresh, without your old settings.")
        }
    }

    /// Why a review-first category isn't preselected; nil for safe ones.
    var reviewReason: String? {
        switch self {
        case .deviceSupport: String(localized: "Xcode copies them again from a device, which takes several minutes per iOS version.")
        case .oldInstallers: String(localized: "You may keep some to reinstall offline or to install an older version.")
        case .largeOldFiles: String(localized: "These are your own files. App Updater only knows they are big and unopened.")
        case .xcodeArchives: String(localized: "Without the archive you can't symbolicate crash reports of that build or export it again.")
        case .claudeLeftovers: String(localized: "Quit Claude first. Cowork downloads its VM image again the next time you use it.")
        case .updateBackups: String(localized: "Removing a backup turns off Undo for that update in History.")
        case .removedAppLeftovers: String(localized: "If you reinstall the app later, its settings and local data will be gone.")
        default: nil
        }
    }

    /// Trash items skip the Trash: they are deleted for good.
    var isPermanent: Bool { self == .trash }
}

extension CleanupItem {
    /// Evidence shown per item: when it was last used, modified, opened or trashed.
    var evidence: String {
        let accessed = lastAccessed.map(RelativeDay.text)
        let modified = lastModified.map(RelativeDay.text)
        switch category {
        case .userCaches, .packageManagerCaches, .deviceSupport, .claudeLeftovers:
            return accessed.map { String(localized: "Used \($0)") } ?? "—"
        case .oldInstallers, .largeOldFiles:
            return accessed.map { String(localized: "Opened \($0)") } ?? "—"
        case .trash:
            return (modified ?? accessed).map { String(localized: "Trashed \($0)") } ?? "—"
        case .xcodeArchives:
            return (modified ?? accessed).map { String(localized: "Created \($0)") } ?? "—"
        case .updateBackups:
            return (modified ?? accessed).map { String(localized: "Updated \($0)") } ?? "—"
        case .xcodeDerivedData, .logs, .simulatorCaches, .removedAppLeftovers:
            return (modified ?? accessed).map { String(localized: "Modified \($0)") } ?? "—"
        }
    }

    /// "~/Library/Caches/com.spotify.client".
    var displayPath: String { (url.path as NSString).abbreviatingWithTildeInPath }
}

/// "today", "yesterday", "3 days ago", "5 months ago".
enum RelativeDay {
    static func text(_ date: Date) -> String { text(date, now: Date()) }

    static func text(_ date: Date, now: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "yesterday")
        }
        return date.formatted(.relative(presentation: .numeric, unitsStyle: .wide))
    }
}
