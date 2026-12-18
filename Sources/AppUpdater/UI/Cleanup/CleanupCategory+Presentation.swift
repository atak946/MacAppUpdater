import Foundation
import MaintenanceCore
import SwiftUI

// MARK: - Category presentation

extension CleanupCategory {
    /// Localized name shown on cards and chips.
    var title: String {
        switch self {
        case .userCaches: String(localized: "App Caches")
        case .logs: String(localized: "Logs")
        case .xcodeDerivedData: String(localized: "Xcode Derived Data")
        case .xcodeArchives: String(localized: "Xcode Archives")
        case .deviceSupport: String(localized: "Device Support")
        case .simulatorCaches: String(localized: "Simulator Caches")
        case .packageManagerCaches: String(localized: "Package Manager Caches")
        case .trash: String(localized: "Trash")
        case .oldInstallers: String(localized: "Old Installers")
        case .largeOldFiles: String(localized: "Large Old Files")
        case .removedAppLeftovers: String(localized: "Leftovers of Removed Apps")
        case .updateBackups: String(localized: "Update Backups")
        case .claudeLeftovers: String(localized: "Claude")
        case .projectArtifacts: String(localized: "Project Build Folders")
        case .aiModels: String(localized: "AI Models")
        case .appDataCaches: String(localized: "App Data Caches")
        case .homebrewOldVersions: String(localized: "Old Homebrew Versions")
        case .simulators: String(localized: "Simulators")
        case .rustToolchains: String(localized: "Rust Toolchains")
        case .dockerData: String(localized: "Docker")
        case .localSnapshots: String(localized: "Time Machine Local Snapshots")
        case .unusedApps: String(localized: "Unused Apps")
        case .oldXcodeVersions: String(localized: "Other Xcode Versions")
        case .androidSDK: String(localized: "Android SDK")
        case .deviceBackups: String(localized: "iPhone and iPad Backups")
        case .messageAttachments: String(localized: "Mail and Messages Attachments")
        case .deviceFirmware: String(localized: "Device Software Updates")
        case .editorLeftovers: String(localized: "Old Editor Versions")
        case .partialDownloads: String(localized: "Unfinished Downloads")
        case .brokenLaunchAgents: String(localized: "Broken Login Items")
        case .duplicates: String(localized: "Duplicate Files")
        }
    }

    /// One-line explanation of what the category holds and whether it is safe to remove.
    var summary: String {
        switch self {
        case .userCaches: String(localized: "Temporary files apps rebuild on demand.")
        case .logs: String(localized: "Diagnostic and crash logs older than a few days.")
        case .xcodeDerivedData: String(localized: "Build products and indexes Xcode recreates.")
        case .xcodeArchives: String(localized: "App archives you may need for symbolication or re-export.")
        case .deviceSupport: String(localized: "Debug symbols for iOS, watchOS and tvOS versions.")
        case .simulatorCaches: String(localized: "Simulator caches and unavailable devices.")
        case .packageManagerCaches: String(localized: "Download caches of npm, Homebrew, Gradle and others.")
        case .trash: String(localized: "Items already in the Trash; removed permanently.")
        case .oldInstallers: String(localized: "Disk images and installers in Downloads.")
        case .largeOldFiles: String(localized: "Big files you haven't opened in a long time.")
        case .removedAppLeftovers: String(localized: "Settings and data of apps that are no longer installed.")
        case .updateBackups: String(localized: "Previous app versions kept to undo an update.")
        case .claudeLeftovers: String(localized: "Old Claude Code versions, the Cowork VM image and Claude desktop caches.")
        case .projectArtifacts: String(localized: "node_modules, Rust target and other build output of projects you haven't touched lately.")
        case .aiModels: String(localized: "Local AI models downloaded by Hugging Face, Ollama and LM Studio.")
        case .appDataCaches: String(localized: "Caches that apps such as VS Code and Slack keep outside the Caches folder.")
        case .homebrewOldVersions: String(localized: "Previous versions of Homebrew packages kept after an upgrade.")
        case .simulators: String(localized: "Old simulator runtimes and simulators Xcode can no longer use.")
        case .rustToolchains: String(localized: "Rust toolchains installed with rustup other than your default one.")
        case .dockerData: String(localized: "Unused Docker images and build cache. Volumes are never touched.")
        case .localSnapshots: String(localized: "Snapshots Time Machine keeps on this disk between backups.")
        case .unusedApps: String(localized: "Apps you haven't opened in a long time, removed with their leftovers.")
        case .oldXcodeVersions: String(localized: "Extra copies of Xcode besides the one in use.")
        case .androidSDK: String(localized: "Older Android platforms, system images, build tools and emulators.")
        case .deviceBackups: String(localized: "Backups of iPhone and iPad made with Finder.")
        case .messageAttachments: String(localized: "Attachments saved by Mail and Messages.")
        case .deviceFirmware: String(localized: "iPhone and iPad software update files (.ipsw).")
        case .editorLeftovers: String(localized: "Superseded VS Code extension versions and folders of old JetBrains IDE versions.")
        case .partialDownloads: String(localized: "Browser downloads that never finished.")
        case .brokenLaunchAgents: String(localized: "Background items whose program no longer exists.")
        case .duplicates: String(localized: "Extra copies of identical files. One copy of each is always kept.")
        }
    }

    /// Monochrome outline glyph (demo `.cglyph`).
    var symbol: String {
        switch self {
        case .userCaches: "archivebox"
        case .logs: "doc.text"
        case .xcodeDerivedData: "hammer"
        case .xcodeArchives: "shippingbox"
        case .deviceSupport: "iphone"
        case .simulatorCaches: "ipad.and.iphone"
        case .packageManagerCaches: "cube"
        case .trash: "trash"
        case .oldInstallers: "arrow.down.app"
        case .largeOldFiles: "tray.full"
        case .removedAppLeftovers: "app.dashed"
        case .updateBackups: "arrow.uturn.backward"
        case .claudeLeftovers: "asterisk"
        case .projectArtifacts: "folder.badge.gearshape"
        case .aiModels: "brain"
        case .appDataCaches: "square.stack.3d.up"
        case .homebrewOldVersions: "mug"
        case .simulators: "iphone.gen3"
        case .rustToolchains: "gearshape.2"
        case .dockerData: "shippingbox.circle"
        case .localSnapshots: "clock.arrow.circlepath"
        case .unusedApps: "app.badge.clock"
        case .oldXcodeVersions: "hammer.circle"
        case .androidSDK: "apps.iphone"
        case .deviceBackups: "externaldrive.badge.timemachine"
        case .messageAttachments: "paperclip"
        case .deviceFirmware: "iphone.and.arrow.forward"
        case .editorLeftovers: "chevron.left.forwardslash.chevron.right"
        case .partialDownloads: "arrow.down.circle.dotted"
        case .brokenLaunchAgents: "bolt.slash"
        case .duplicates: "doc.on.doc"
        }
    }

    /// Needs a second look before removing: never preselected and flagged with "Review".
    var needsReview: Bool { !isSelectedByDefault }
}

// MARK: - Glyph

/// Monochrome category symbol on a sunken rounded square (demo `.cglyph`).
struct CleanupGlyph: View {
    let category: CleanupCategory
    var size: CGFloat = 32
    var tint: Color = Theme.Palette.textSecondary

    var body: some View {
        DemoGlyph(symbol: category.symbol, size: size, tint: tint).accessibilityHidden(true)
    }
}

// MARK: - Formatting

enum CleanupFormat {
    /// Demo `gb()`: "12.4 GB", "410 MB", "20 KB" — one decimal from a gigabyte up.
    static func bytes(_ value: Int64) -> String {
        let bytes = Double(value)
        if bytes >= 1e9 {
            return String(localized: "\((bytes / 1e9).formatted(.number.precision(.fractionLength(1)))) GB")
        }
        if bytes >= 1e6 { return String(localized: "\(Int((bytes / 1e6).rounded())) MB") }
        return String(localized: "\(max(Int((bytes / 1e3).rounded()), 0)) KB")
    }

    /// Free space as the sidebar and System page show it: whole gigabytes from 10 GB up ("158 GB").
    static func roundedBytes(_ value: Int64) -> String {
        guard Double(value) >= 1e10 else { return bytes(value) }
        return String(localized: "\(Int((Double(value) / 1e9).rounded())) GB")
    }

    /// Applications demo `fmt()`: "1.41 GB", "236 MB", "3.1 MB", "14 KB".
    static func preciseBytes(_ value: Int64) -> String {
        let bytes = Double(value)
        if bytes >= 1e9 {
            return String(localized: "\((bytes / 1e9).formatted(.number.precision(.fractionLength(2)))) GB")
        }
        if bytes >= 1e7 { return String(localized: "\(Int((bytes / 1e6).rounded())) MB") }
        if bytes >= 1e6 {
            return String(localized: "\((bytes / 1e6).formatted(.number.precision(.fractionLength(1)))) MB")
        }
        return String(localized: "\(max(Int((bytes / 1e3).rounded()), 1)) KB")
    }

    /// "~/Library/Caches" for the folder that holds the item.
    static func location(of url: URL) -> String {
        (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }
}
