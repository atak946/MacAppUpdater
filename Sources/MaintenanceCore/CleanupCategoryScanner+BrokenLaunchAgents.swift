import Foundation

/// `.brokenLaunchAgents`: per-user launch agents whose program no longer exists. Never selected by default.
extension CleanupCategoryScanner {
    private static let launchAgentsFolder = "Library/LaunchAgents"
    private static let launchAgentExtension = "plist"
    /// Programs on external volumes may only be missing because the disk is not connected.
    private static let externalVolumesPrefix = "/Volumes/"

    func brokenLaunchAgents() throws -> [CleanupItem] {
        try inspector.children(of: locations.url(Self.launchAgentsFolder)).compactMap { url in
            try Task.checkCancellation()
            guard url.pathExtension.lowercased() == Self.launchAgentExtension, inspector.isRegularFile(url),
                  let job = brokenJob(at: url) else { return nil }
            let owner = Self.looksLikeBundleIdentifier(job.label) ? job.label : nil
            return try makeItem(url, category: .brokenLaunchAgents, displayName: job.label, owner: owner)
        }
    }

    /// The job defined at `url` when its program is an absolute local path that does not exist.
    /// Nil for unreadable plists, bare command names (resolved through `PATH`) and `/Volumes/` paths.
    private func brokenJob(at url: URL) -> LaunchdJobDefinition? {
        guard let data = try? Data(contentsOf: url),
              let job = try? LaunchdJobDefinition.parse(data),
              let program = job.executablePath,
              program.hasPrefix("/"),
              !program.hasPrefix(Self.externalVolumesPrefix) else { return nil }
        return inspector.fileManager.fileExists(atPath: program) ? nil : job
    }
}
