import Foundation
import os

/// Finds the Chromium/Electron caches apps keep under `~/Library/Application Support/<App>/`
/// (`.appDataCaches`): one item per cache folder, at the app folder or inside profile folders
/// such as `Google/Chrome/Default` or `Slack/Partitions/<name>`. Apps that are running are skipped.
struct AppDataCacheFinder: Sendable {
    // MARK: Constants

    /// Cache folder names (relative to the folder holding them) apps rebuild on demand.
    static let cacheFolderNames = [
        "Cache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache",
        "ShaderCache", "GrShaderCache", "Service Worker/CacheStorage", "Service Worker/ScriptCache",
        "CachedData", "CachedExtensionVSIXs",
    ]
    /// Last components of the cache names: folders never descended into when looking for profiles.
    private static let cacheLeafNames = Set(cacheFolderNames.compactMap { $0.split(separator: "/").last.map(String.init) })
    /// Vendor folders whose app lives one level down, with the app's readable name.
    static let vendorAppFolders: [(path: String, name: String)] = [
        ("Google/Chrome", "Google Chrome"),
        ("Google/Chrome Beta", "Google Chrome Beta"),
        ("Google/Chrome Canary", "Google Chrome Canary"),
        ("BraveSoftware/Brave-Browser", "Brave Browser"),
        ("BraveSoftware/Brave-Browser-Beta", "Brave Browser Beta"),
    ]
    /// Lowercased prefixes of app folders never scanned (system or this app's own).
    private static let excludedPrefixes = ["com.apple.", "com.macappupdater"]
    /// Lowercased app folder names never scanned. `Claude` belongs to `.claudeLeftovers`.
    private static let excludedNames: Set<String> = ["macappupdater", "app updater", "claude"]
    /// How deep below an app folder a profile folder holding caches may be (`Partitions/<name>`).
    private static let maximumProfileDepth = 2
    private static let logger = Logger(subsystem: "com.macappupdater", category: "AppDataCacheFinder")

    /// An app's folder, the name it is shown with and the names it may run under.
    private struct AppFolder {
        let url: URL
        let displayName: String
        let owner: String?
        /// Child folder names left out because they are scanned as apps of their own.
        let skippedChildren: Set<String>
    }

    let locations: CleanupLocations
    let inspector: CleanupFileInspector
    /// Captured once per scan by the caller.
    let runningAppNames: Set<String>
    /// Builds an item from the cache folder, its display name and its owner bundle identifier.
    let makeItem: @Sendable (URL, String, String?) throws -> CleanupItem?

    // MARK: Items

    func items() throws -> [CleanupItem] {
        let folders = appFolders()
        let idle = folders.filter { !isRunning($0) }
        if idle.count < folders.count {
            Self.logger.info("App data caches: skipped \(folders.count - idle.count) running apps")
        }
        return try idle.flatMap(cacheItems(in:))
    }

    private func cacheItems(in app: AppFolder) throws -> [CleanupItem] {
        try Task.checkCancellation()
        return try profileFolders(of: app).flatMap { profile in
            try Self.cacheFolderNames.compactMap { name in
                let url = profile.url.appendingPathComponent(name, isDirectory: true)
                guard inspector.isDirectory(url) else { return nil }
                let relative = profile.relativePath.isEmpty ? name : "\(profile.relativePath)/\(name)"
                return try makeItem(url, "\(app.displayName) — \(relative)", app.owner)
            }
        }
    }

    // MARK: App folders

    private func appFolders() -> [AppFolder] {
        inspector.children(of: locations.applicationSupport).filter(inspector.isDirectory).flatMap { url -> [AppFolder] in
            let name = url.lastPathComponent
            guard !Self.isExcluded(name) else { return [] }
            let vendorApps = Self.vendorAppFolders.filter { $0.path.hasPrefix("\(name)/") }.compactMap { vendor in
                let appURL = locations.applicationSupport.appendingPathComponent(vendor.path, isDirectory: true)
                return inspector.isDirectory(appURL)
                    ? AppFolder(url: appURL, displayName: vendor.name, owner: nil, skippedChildren: []) : nil
            }
            let owner = CleanupCategoryScanner.looksLikeBundleIdentifier(name) ? name : nil
            let skipped = Set(vendorApps.map(\.url.lastPathComponent))
            return [AppFolder(url: url, displayName: name, owner: owner, skippedChildren: skipped)] + vendorApps
        }
    }

    static func isExcluded(_ folderName: String) -> Bool {
        let lowered = folderName.lowercased()
        return excludedNames.contains(lowered) || excludedPrefixes.contains(where: lowered.hasPrefix)
    }

    /// Matches the folder and display names against the running apps' names, ignoring case.
    private func isRunning(_ app: AppFolder) -> Bool {
        [app.url.lastPathComponent, app.displayName].contains { runningAppNames.contains($0.lowercased()) }
    }

    // MARK: Profiles

    /// A folder that may hold caches, with its path relative to the app folder ("" for the app folder).
    private struct ProfileFolder {
        let url: URL
        let relativePath: String

        func child(_ url: URL) -> ProfileFolder {
            let name = url.lastPathComponent
            return ProfileFolder(url: url, relativePath: relativePath.isEmpty ? name : "\(relativePath)/\(name)")
        }
    }

    /// The app folder itself plus sub-folders up to `maximumProfileDepth` levels down.
    private func profileFolders(of app: AppFolder) throws -> [ProfileFolder] {
        var level = [ProfileFolder(url: app.url, relativePath: "")]
        var found = level
        for depth in 1...Self.maximumProfileDepth {
            try Task.checkCancellation()
            level = level.flatMap { parent in
                inspector.children(of: parent.url)
                    .filter { isProfileCandidate($0, depth: depth, app: app) }
                    .map(parent.child)
            }
            found += level
        }
        return found
    }

    /// Folders that may hold caches: not a cache itself and not an app scanned on its own.
    private func isProfileCandidate(_ url: URL, depth: Int, app: AppFolder) -> Bool {
        let name = url.lastPathComponent
        if depth == 1 && app.skippedChildren.contains(name) { return false }
        return !Self.cacheLeafNames.contains(name) && inspector.isDirectory(url)
    }
}
