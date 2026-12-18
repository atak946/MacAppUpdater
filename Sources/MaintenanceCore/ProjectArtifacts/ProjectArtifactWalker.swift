import Foundation
import os

/// One recognized build-output folder inside a project root.
struct DiscoveredArtifact: Sendable, Hashable {
    let url: URL
    let kind: ProjectArtifactKind
}

/// A folder that holds at least one recognized build-output folder.
struct DiscoveredProject: Sendable {
    let root: URL
    let artifacts: [DiscoveredArtifact]
    /// Newest modification date among the root's direct children, artifact folders excluded.
    let newestActivity: Date?

    var name: String { root.lastPathComponent }
    var isRust: Bool { artifacts.contains { $0.kind == .cargoTarget } }
}

/// Walks home depth-first, bounded by depth and visited-entry limits, and collects project roots.
/// Never follows symlinks, never enters packages, hidden folders or artifact folders,
/// and skips `~/Library`, `~/.Trash` and every hidden folder at the top of home.
struct ProjectArtifactWalker: Sendable {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "ProjectArtifactWalker")
    /// Folder extensions treated as bundles even when Launch Services does not flag them as packages.
    private static let bundleExtensions: Set<String> = ["app", "bundle", "framework", "xcarchive", "photoslibrary"]

    let home: URL
    let inspector: CleanupFileInspector
    let configuration: CleanupScanConfiguration

    /// Result of looking at one folder's children.
    private struct Listing {
        let artifacts: [DiscoveredArtifact]
        let subfolders: [URL]
        let others: [URL]
    }

    func projects() throws -> [DiscoveredProject] {
        var pending: [(url: URL, depth: Int)] = [(home, 0)]
        var projects: [DiscoveredProject] = []
        var visited = 0
        while let next = pending.popLast() {
            try Task.checkCancellation()
            let (folder, depth) = next
            let children = visibleChildren(of: folder, depth: depth)
            visited += children.count
            if visited > configuration.projectArtifactMaximumVisitedEntries {
                Self.logger.info("Project artifact walk stopped at the visited-entry limit")
                break
            }
            let listing = classify(children)
            if let project = project(at: folder, listing: listing) { projects.append(project) }
            if depth + 1 < configuration.projectArtifactMaximumDepth {
                pending += listing.subfolders.reversed().map { ($0, depth + 1) }
            }
        }
        return projects
    }

    // MARK: Listing

    /// Children of `folder` (symlinks already excluded); at the top of home, drops hidden and skipped folders.
    private func visibleChildren(of folder: URL, depth: Int) -> [URL] {
        let children = inspector.children(of: folder)
        guard depth == 0 else { return children }
        return children.filter { child in
            let name = child.lastPathComponent
            return !name.hasPrefix(".") && !ProjectArtifactFinder.skippedHomeFolders.contains(name)
        }
    }

    private func classify(_ children: [URL]) -> Listing {
        let siblingNames = Set(children.map(\.lastPathComponent))
        var artifacts: [DiscoveredArtifact] = []
        var subfolders: [URL] = []
        var others: [URL] = []
        for child in children {
            guard isWalkableFolder(child) else {
                others.append(child)
                continue
            }
            if let kind = ProjectArtifactKind.detect(child, siblingNames: siblingNames, inspector: inspector) {
                artifacts.append(DiscoveredArtifact(url: child, kind: kind))
            } else {
                others.append(child)
                if !child.lastPathComponent.hasPrefix(".") { subfolders.append(child) }
            }
        }
        return Listing(artifacts: artifacts, subfolders: subfolders, others: others)
    }

    /// A real folder (not a symlink, package or bundle).
    private func isWalkableFolder(_ url: URL) -> Bool {
        guard inspector.isDirectory(url),
              !Self.bundleExtensions.contains(url.pathExtension.lowercased()) else { return false }
        return (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true
    }

    private func project(at root: URL, listing: Listing) -> DiscoveredProject? {
        guard !listing.artifacts.isEmpty else { return nil }
        let newest = listing.others.compactMap(inspector.modificationDate(of:)).max()
        return DiscoveredProject(root: root, artifacts: listing.artifacts, newestActivity: newest)
    }
}
