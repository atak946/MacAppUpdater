import Foundation

/// `.brokenLaunchAgents`: launchd jobs whose program no longer exists. Never selected by default.
/// Covers the user's launch agents and, when `locations.systemLibrary` is set, the root-owned jobs in
/// `/Library/LaunchAgents` and `/Library/LaunchDaemons` (removed by `TrashCleaner` after a password prompt).
extension CleanupCategoryScanner {
    private static let launchAgentsFolder = "Library/LaunchAgents"
    private static let launchAgentExtension = "plist"
    /// Programs on external volumes may only be missing because the disk is not connected.
    private static let externalVolumesPrefix = "/Volumes/"

    func brokenLaunchAgents() throws -> [CleanupItem] {
        let userJobs = try inspector.children(of: locations.url(Self.launchAgentsFolder)).compactMap { url -> CleanupItem? in
            try Task.checkCancellation()
            guard let job = brokenJob(at: url) else { return nil }
            return try makeItem(url, category: .brokenLaunchAgents, displayName: job.label, owner: owner(of: job))
        }
        let systemJobs = try locations.systemLaunchFolders.flatMap { folder -> [CleanupItem] in
            try inspector.children(of: folder).compactMap { url -> CleanupItem? in
                try Task.checkCancellation()
                guard let job = brokenJob(at: url) else { return nil }
                return try systemItem(url, job: job)
            }
        }
        return userJobs + systemJobs
    }

    /// A root-owned job lives outside home, so `makeItem` (home only) does not apply.
    private func systemItem(_ url: URL, job: LaunchdJobDefinition) throws -> CleanupItem? {
        let size = try inspector.allocatedSize(of: url)
        guard size > 0 else { return nil }
        return CleanupItem(
            url: url,
            category: .brokenLaunchAgents,
            displayName: job.label,
            sizeInBytes: size,
            lastAccessed: inspector.lastAccessDate(of: url),
            ownerBundleIdentifier: owner(of: job),
            lastModified: inspector.modificationDate(of: url)
        )
    }

    private func owner(of job: LaunchdJobDefinition) -> String? {
        Self.looksLikeBundleIdentifier(job.label) ? job.label : nil
    }

    /// The job defined at `url` when it is a regular plist whose program is an absolute local path that
    /// does not exist. Nil for unreadable plists, bare command names (resolved through `PATH`) and `/Volumes/` paths.
    private func brokenJob(at url: URL) -> LaunchdJobDefinition? {
        guard url.pathExtension.lowercased() == Self.launchAgentExtension, inspector.isRegularFile(url),
              let data = try? Data(contentsOf: url),
              let job = try? LaunchdJobDefinition.parse(data),
              let program = job.executablePath,
              program.hasPrefix("/"),
              !program.hasPrefix(Self.externalVolumesPrefix) else { return nil }
        return inspector.fileManager.fileExists(atPath: program) ? nil : job
    }
}
