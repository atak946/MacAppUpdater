import Foundation
import os

/// Finds rebuildable build output in developer projects under home (`.projectArtifacts`):
/// `node_modules`, SwiftPM `.build`, Cargo `target`, .NET `bin`/`obj` and Gradle `build`/`.gradle`.
///
/// Idle projects offer their whole artifact folders. Active projects offer nothing, except a Rust
/// project's `target/<profile>/incremental` folders. Rust projects are skipped entirely while
/// `cargo` or `rustc` runs.
struct ProjectArtifactFinder: Sendable {
    // MARK: Constants

    private static let logger = Logger(subsystem: "com.macappupdater", category: "ProjectArtifactFinder")
    /// Home-level folders never walked: other categories own them, or they are not projects.
    static let skippedHomeFolders: Set<String> = ["Library", ".Trash"]
    /// Processes that may be writing into a Cargo `target` folder.
    static let rustToolchainProcesses: Set<String> = ["cargo", "rustc"]
    /// File names that are never offered, wherever they appear.
    static let neverOfferedNames: Set<String> = ["credentials", "credentials.toml"]
    /// Home-relative folders whose contents are never offered.
    static let neverOfferedFolders = [".cargo"]
    /// Cargo's incremental compilation cache inside each profile folder.
    static let incrementalFolder = "incremental"

    let home: URL
    let inspector: CleanupFileInspector
    let configuration: CleanupScanConfiguration
    let now: Date
    let makeItem: @Sendable (URL, String) throws -> CleanupItem?
    let runningProcessNames: @Sendable () -> Set<String>

    init(
        home: URL,
        inspector: CleanupFileInspector,
        configuration: CleanupScanConfiguration,
        now: Date,
        makeItem: @escaping @Sendable (URL, String) throws -> CleanupItem?,
        runningProcessNames: @escaping @Sendable () -> Set<String> = { RunningProcessNames.current() }
    ) {
        self.home = home
        self.inspector = inspector
        self.configuration = configuration
        self.now = now
        self.makeItem = makeItem
        self.runningProcessNames = runningProcessNames
    }

    func items() throws -> [CleanupItem] {
        let projects = try ProjectArtifactWalker(home: home, inspector: inspector, configuration: configuration)
            .projects()
        guard !projects.isEmpty else { return [] }
        let isRustBusy = !runningProcessNames().isDisjoint(with: Self.rustToolchainProcesses)
        return try projects.flatMap { project in
            try Task.checkCancellation()
            return try items(for: project, isRustBusy: isRustBusy)
        }
    }

    // MARK: Per project

    private func items(for project: DiscoveredProject, isRustBusy: Bool) throws -> [CleanupItem] {
        if isRustBusy && project.isRust {
            Self.logger.debug("Skipping a Rust project while cargo or rustc runs")
            return []
        }
        if isIdle(project) {
            return try project.artifacts.compactMap { artifact in
                try offer(artifact.url, "\(project.name) — \(artifact.kind.label)")
            }
        }
        return try project.artifacts
            .filter { $0.kind == .cargoTarget }
            .flatMap { try incrementalItems(in: $0.url, projectName: project.name) }
    }

    /// Idle when the newest change among the root's direct children (artifacts excluded) is old enough.
    private func isIdle(_ project: DiscoveredProject) -> Bool {
        guard let newest = project.newestActivity ?? inspector.modificationDate(of: project.root) else {
            return false
        }
        return newest < now.addingTimeInterval(-configuration.projectArtifactMinimumIdleAge)
    }

    /// `target/<profile>/incremental` folders of an active Rust project; they only slow the next build.
    private func incrementalItems(in target: URL, projectName: String) throws -> [CleanupItem] {
        try inspector.children(of: target).filter(inspector.isDirectory).compactMap { profile in
            let incremental = profile.appendingPathComponent(Self.incrementalFolder)
            guard inspector.isDirectory(incremental) else { return nil }
            let name = "\(projectName) — \(target.lastPathComponent)/\(profile.lastPathComponent)/\(Self.incrementalFolder)"
            return try offer(incremental, name)
        }
    }

    // MARK: Guards

    private func offer(_ url: URL, _ displayName: String) throws -> CleanupItem? {
        guard !isNeverOffered(url) else { return nil }
        return try makeItem(url, displayName)
    }

    /// Credentials files and anything inside `~/.cargo` (e.g. installed binaries) are never offered.
    func isNeverOffered(_ url: URL) -> Bool {
        if Self.neverOfferedNames.contains(url.lastPathComponent) { return true }
        return Self.neverOfferedFolders.contains { folder in
            let protected = home.appendingPathComponent(folder)
            return url.cleanupIsStrictlyInside(protected)
                || url.cleanupCanonicalPath == protected.cleanupCanonicalPath
        }
    }
}
