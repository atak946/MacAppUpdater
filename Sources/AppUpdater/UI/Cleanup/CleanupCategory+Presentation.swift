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
