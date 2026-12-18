import Foundation

// Public contract shared by the cleanup engine and the Cleanup screen.
// Change only additively: the UI is built against these shapes.

/// A kind of reclaimable space. Titles and descriptions are localized in the app target.
public enum CleanupCategory: String, CaseIterable, Sendable, Codable, Hashable {
    /// `~/Library/Caches` of apps (not system or this app's own cache).
    case userCaches
    /// `~/Library/Logs` and app crash/diagnostic logs older than a few days.
    case logs
    /// Xcode `DerivedData`.
    case xcodeDerivedData
    /// Xcode `Archives` (only listed, never auto-selected).
    case xcodeArchives
    /// `~/Library/Developer/Xcode/iOS DeviceSupport` (and watchOS/tvOS) entries.
    case deviceSupport
    /// CoreSimulator caches and unavailable simulator devices.
    case simulatorCaches
    /// npm, yarn, pnpm, Gradle, NuGet, CocoaPods, SwiftPM and Homebrew download caches.
    case packageManagerCaches
    /// Items in the user's Trash.
    case trash
    /// `.dmg` / `.pkg` / `.zip` installers in Downloads older than the age threshold.
    case oldInstallers
    /// Files above the size threshold not opened for a long time (home folder, outside Library).
    case largeOldFiles
    /// `~/Library` data named after a bundle identifier no installed app has (only listed, never auto-selected).
    case removedAppLeftovers
    /// Copies of previous app versions App Updater keeps to undo an update (only listed, never auto-selected).
    case updateBackups
    /// Old Claude Code builds, the Cowork VM image and Claude desktop caches (only listed, never auto-selected).
    case claudeLeftovers
    /// Rebuildable build output of developer projects: `node_modules`, `.build`, Cargo `target`,
    /// .NET `bin`/`obj` (only listed, never auto-selected).
    case projectArtifacts
    /// Downloaded local AI models: Hugging Face, Ollama, LM Studio (only listed, never auto-selected).
    case aiModels
    /// Caches apps keep under `~/Library/Application Support` (Electron `Cache`, `Code Cache`, `GPUCache`...).
    case appDataCaches
    /// Outdated Homebrew formula and cask versions that `brew cleanup` removes.
    case homebrewOldVersions
    /// Old simulator runtimes and unavailable simulator devices, removed with `simctl` (permanent).
    case simulators
    /// Rust toolchains other than the default one, removed with `rustup toolchain uninstall` (permanent).
    case rustToolchains
    /// Unused Docker images and build cache, removed with `docker` prune commands; never volumes (permanent).
    case dockerData
    /// Time Machine local snapshots, removed with `tmutil` (permanent).
    case localSnapshots
    /// Apps not opened for a long time, removed with their leftovers like an uninstall.
    case unusedApps
    /// Extra Xcode copies in /Applications other than the selected one.
    case oldXcodeVersions
    /// Old Android SDK platforms, system images, build tools and emulators.
    case androidSDK
    /// iPhone and iPad backups made by Finder.
    case deviceBackups
    /// Attachments saved by Mail and Messages.
    case messageAttachments
    /// iPhone and iPad software update files (`.ipsw`).
    case deviceFirmware
    /// Superseded VS Code-family extension versions and old JetBrains IDE folders.
    case editorLeftovers
    /// Unfinished browser downloads in Downloads.
    case partialDownloads
    /// Login items (LaunchAgents) whose program no longer exists.
    case brokenLaunchAgents
    /// Extra copies of identical files; one copy of each group is always kept.
    case duplicates

    /// Whether the category's items start out selected after a scan. Risky ones are opt-in.
    public var isSelectedByDefault: Bool {
        switch self {
        case .userCaches, .logs, .xcodeDerivedData, .simulatorCaches, .packageManagerCaches, .trash,
             .appDataCaches, .homebrewOldVersions, .deviceFirmware, .editorLeftovers, .partialDownloads: true
        case .xcodeArchives, .deviceSupport, .oldInstallers, .largeOldFiles, .removedAppLeftovers, .updateBackups, .claudeLeftovers,
             .projectArtifacts, .aiModels, .simulators, .rustToolchains, .dockerData, .localSnapshots,
             .unusedApps, .oldXcodeVersions, .androidSDK, .deviceBackups, .messageAttachments,
             .brokenLaunchAgents, .duplicates: false
        }
    }
}

/// One removable file or folder found by a scan.
public struct CleanupItem: Identifiable, Sendable, Hashable {
    public var id: String { url.path }
    public let url: URL
    public let category: CleanupCategory
    /// File name, or a friendlier label such as "Xcode — DerivedData/MyApp-abc".
    public let displayName: String
    /// Allocated size on disk, including folder contents.
    public let sizeInBytes: Int64
    public let lastAccessed: Date?
    /// Last modification, shown as evidence where the access date says little (removed-app leftovers).
    public let lastModified: Date?
    /// Bundle identifier of the app owning a cache, when known (used for icons).
    public let ownerBundleIdentifier: String?

    public init(
        url: URL,
        category: CleanupCategory,
        displayName: String,
        sizeInBytes: Int64,
        lastAccessed: Date? = nil,
        ownerBundleIdentifier: String? = nil,
        lastModified: Date? = nil
    ) {
        self.url = url
        self.category = category
        self.displayName = displayName
        self.sizeInBytes = sizeInBytes
        self.lastAccessed = lastAccessed
        self.ownerBundleIdentifier = ownerBundleIdentifier
        self.lastModified = lastModified
    }
}

/// All items of one category, largest first.
public struct CleanupGroup: Identifiable, Sendable, Hashable {
    public var id: CleanupCategory { category }
    public let category: CleanupCategory
    public let items: [CleanupItem]
    public var totalSize: Int64 { items.reduce(0) { $0 + $1.sizeInBytes } }

    public init(category: CleanupCategory, items: [CleanupItem]) {
        self.category = category
        self.items = items
    }
}

/// Result of a scan; groups are ordered by total size, empty categories omitted.
public struct CleanupScanReport: Sendable, Hashable {
    public let groups: [CleanupGroup]
    public let scannedAt: Date
    public var totalSize: Int64 { groups.reduce(0) { $0 + $1.totalSize } }

    public init(groups: [CleanupGroup], scannedAt: Date) {
        self.groups = groups
        self.scannedAt = scannedAt
    }
}

/// Reported while scanning, one category at a time.
public struct CleanupScanProgress: Sendable, Hashable {
    public let category: CleanupCategory
    /// 0...1 over all requested categories.
    public let fractionCompleted: Double
    /// What the finished category found.
    public let foundBytes: Int64
    public let foundItems: Int

    public init(category: CleanupCategory, fractionCompleted: Double, foundBytes: Int64 = 0, foundItems: Int = 0) {
        self.category = category
        self.fractionCompleted = fractionCompleted
        self.foundBytes = foundBytes
        self.foundItems = foundItems
    }
}

public protocol CleanupScanning: Sendable {
    func scan(
        categories: Set<CleanupCategory>,
        progress: @escaping @Sendable (CleanupScanProgress) -> Void
    ) async throws -> CleanupScanReport
}

/// An item that could not be removed and why.
public struct CleanupFailure: Sendable, Hashable {
    public let item: CleanupItem
    public let reason: String

    public init(item: CleanupItem, reason: String) {
        self.item = item
        self.reason = reason
    }
}

public struct CleanupResult: Sendable, Hashable {
    public let removed: [CleanupItem]
    public let failed: [CleanupFailure]
    /// Where each item moved to the Trash now lives, keyed by `CleanupItem.id`; used to put items back.
    public let trashedLocations: [CleanupItem.ID: URL]
    public var reclaimedBytes: Int64 { removed.reduce(0) { $0 + $1.sizeInBytes } }

    public init(removed: [CleanupItem], failed: [CleanupFailure], trashedLocations: [CleanupItem.ID: URL] = [:]) {
        self.removed = removed
        self.failed = failed
        self.trashedLocations = trashedLocations
    }
}

/// Finds a category's items asynchronously before the synchronous per-category scan (for items that
/// need a command such as `simctl`, `docker` or Spotlight). Throwing skips only that category.
public protocol CleanupPrefetching: Sendable {
    func items() async throws -> [CleanupItem]
}

/// Removes items. Implementations move to the Trash (recoverable) except for the Trash category itself.
public protocol CleanupPerforming: Sendable {
    func clean(_ items: [CleanupItem]) async -> CleanupResult
    /// Same as `clean(_:)`, calling `progress` after each item with whether it was removed.
    func clean(_ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void) async -> CleanupResult
}

extension CleanupPerforming {
    /// Cleaners without per-item progress report every item once the whole run is done.
    public func clean(_ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void) async -> CleanupResult {
        let result = await clean(items)
        result.removed.forEach { progress($0, true) }
        result.failed.forEach { progress($0.item, false) }
        return result
    }
}
