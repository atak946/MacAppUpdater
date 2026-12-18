import Foundation
import MaintenanceCore

/// Copy of the Cleanup page that follows the demo (docs/ideas/ui-redesign/pages/cleanup.html).
extension CleanupCategory {
    /// Display order inside the "Safe to remove" and "Review first" sections.
    static let displayOrder: [CleanupCategory] = [
        .xcodeDerivedData, .userCaches, .appDataCaches, .packageManagerCaches, .homebrewOldVersions, .logs, .trash,
        .simulatorCaches, .deviceFirmware, .editorLeftovers, .partialDownloads, .simulators, .deviceSupport,
        .androidSDK, .projectArtifacts, .aiModels, .rustToolchains, .dockerData, .localSnapshots, .duplicates,
        .unusedApps, .oldXcodeVersions, .deviceBackups, .messageAttachments, .brokenLaunchAgents, .oldInstallers, .largeOldFiles, .xcodeArchives, .claudeLeftovers,
        .updateBackups, .removedAppLeftovers,
    ]

    /// Where the category's items live.
    var location: String {
        switch self {
        case .xcodeDerivedData: "~/Library/Developer/Xcode/DerivedData"
        case .userCaches: "~/Library/Caches"
        case .packageManagerCaches: "~/Library/Caches · ~/.npm · ~/.gradle · ~/.cargo"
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
        case .projectArtifacts: String(localized: "Project folders in your home")
        case .aiModels: "~/.cache/huggingface · ~/.ollama · ~/.lmstudio"
        case .appDataCaches: "~/Library/Application Support"
        case .homebrewOldVersions: "Homebrew Cellar · Caskroom"
        case .simulators: "~/Library/Developer/CoreSimulator · /Library/Developer/CoreSimulator"
        case .rustToolchains: "~/.rustup/toolchains"
        case .dockerData: "Docker"
        case .localSnapshots: "Time Machine"
        case .unusedApps: "/Applications"
        case .oldXcodeVersions: "/Applications"
        case .androidSDK: "~/Library/Android/sdk · ~/.android/avd"
        case .deviceBackups: "~/Library/Application Support/MobileSync/Backup"
        case .messageAttachments: "Mail Downloads · ~/Library/Messages/Attachments"
        case .deviceFirmware: "~/Library/iTunes · ~/Downloads"
        case .editorLeftovers: "~/.vscode/extensions · ~/Library/Application Support/JetBrains"
        case .partialDownloads: "~/Downloads"
        case .brokenLaunchAgents: "~/Library/LaunchAgents, /Library/LaunchAgents, /Library/LaunchDaemons"
        case .duplicates: String(localized: "Home folder, outside Library")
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
        case .projectArtifacts: String(localized: "The next install or build of that project recreates the folder and takes longer.")
        case .aiModels: String(localized: "The model must be downloaded again before you can use it.")
        case .appDataCaches: String(localized: "Apps rebuild these caches on next launch.")
        case .homebrewOldVersions: String(localized: "Homebrew deletes them for good. To go back to one, install it again.")
        case .simulators: String(localized: "Removed runtimes and devices are deleted for good. Xcode can download a runtime again from Settings › Components.")
        case .rustToolchains: String(localized: "rustup removes them for good. Projects pinned to one install it again on the next build.")
        case .dockerData: String(localized: "Docker deletes them for good. Images download and layers rebuild when a container needs them.")
        case .localSnapshots: String(localized: "The snapshots are deleted for good. Backups on your Time Machine disk are not affected.")
        case .unusedApps: String(localized: "The app and its leftover files go to the Trash, like an uninstall.")
        case .oldXcodeVersions: String(localized: "The Xcode copy goes to the Trash.")
        case .androidSDK: String(localized: "Android Studio downloads a removed SDK component again when a project needs it.")
        case .deviceBackups: String(localized: "You can't restore a device from a removed backup.")
        case .messageAttachments: String(localized: "Removed Messages attachments no longer open in their conversation. Mail downloads them again from the server.")
        case .deviceFirmware: String(localized: "Finder downloads the software again when it needs to update or restore a device.")
        case .editorLeftovers: String(localized: "Editors keep using the newest versions. Old IDE settings are gone after they've been migrated.")
        case .partialDownloads: String(localized: "The download can't be resumed; start it again if you still need it.")
        case .brokenLaunchAgents: String(localized: "macOS stops trying to start the missing program.")
        case .duplicates: String(localized: "The extra copies go to the Trash. The kept copy stays where it is.")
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
        case .projectArtifacts: String(localized: "The folder may hold a built app or binary you still use. Rebuilding can take a while.")
        case .aiModels: String(localized: "Models are often several gigabytes and slow to download again.")
        case .simulators: String(localized: "Each simulator keeps its own apps and data, and a runtime takes a while to download again.")
        case .rustToolchains: String(localized: "A project may pin this toolchain in rust-toolchain.toml.")
        case .dockerData: String(localized: "Pulling or building these images again can take a long time.")
        case .localSnapshots: String(localized: "You can't restore from these snapshots afterwards until the next backup.")
        case .unusedApps: String(localized: "App Updater only knows when the app was last opened, not whether you still need it.")
        case .oldXcodeVersions: String(localized: "You may keep another Xcode to build older projects or try a beta.")
        case .androidSDK: String(localized: "Emulators keep their installed apps and data.")
        case .deviceBackups: String(localized: "This may be the only backup of a device. Check that an iCloud or newer backup exists.")
        case .messageAttachments: String(localized: "Messages attachments may be the only copy of a photo or file someone sent you.")
        case .brokenLaunchAgents: String(localized: "The program may live on a disk that isn't connected right now.")
        case .duplicates: String(localized: "Some copies may be needed where they are, for example inside a project.")
        default: nil
        }
    }

    /// Trash items and Homebrew versions (removed by `brew cleanup`) skip the Trash: they are deleted for good.
    var isPermanent: Bool {
        switch self {
        case .trash, .homebrewOldVersions, .simulators, .rustToolchains, .dockerData, .localSnapshots: true
        default: false
        }
    }
}

extension CleanupItem {
    /// Evidence shown per item: when it was last used, modified, opened or trashed.
    var evidence: String {
        let accessed = lastAccessed.map(RelativeDay.text)
        let modified = lastModified.map(RelativeDay.text)
        switch category {
        case .userCaches, .packageManagerCaches, .deviceSupport, .claudeLeftovers, .appDataCaches, .aiModels,
             .rustToolchains, .androidSDK:
            return accessed.map { String(localized: "Used \($0)") } ?? "—"
        case .oldInstallers, .largeOldFiles, .unusedApps, .oldXcodeVersions:
            return accessed.map { String(localized: "Opened \($0)") } ?? "—"
        case .trash:
            return (modified ?? accessed).map { String(localized: "Trashed \($0)") } ?? "—"
        case .xcodeArchives, .localSnapshots:
            return (modified ?? accessed).map { String(localized: "Created \($0)") } ?? "—"
        case .updateBackups:
            return (modified ?? accessed).map { String(localized: "Updated \($0)") } ?? "—"
        case .xcodeDerivedData, .logs, .simulatorCaches, .removedAppLeftovers, .projectArtifacts, .homebrewOldVersions,
             .simulators, .dockerData, .deviceBackups, .messageAttachments, .deviceFirmware, .editorLeftovers, .partialDownloads, .brokenLaunchAgents, .duplicates:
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
