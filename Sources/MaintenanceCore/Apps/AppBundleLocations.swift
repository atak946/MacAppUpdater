import AppKit
import CoreServices
import Foundation

/// Where the app-removal categories look for and accept `.app` bundles: `/Applications` and
/// `~/Applications`, directly or one folder deep (app suites such as "Adobe Photoshop 2025/").
public struct AppBundleLocations: Sendable {
    public let roots: [URL]

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            homeDirectory.appendingPathComponent("Applications", isDirectory: true),
        ].map(\.standardizedFileURL)
    }

    public init(roots: [URL]) {
        self.roots = roots.map(\.standardizedFileURL)
    }

    /// Every app bundle directly in a root or in a first-level subfolder. Symbolic links are skipped.
    func candidateAppBundles() -> [URL] {
        roots.flatMap { root in
            Self.children(of: root).flatMap { child -> [URL] in
                if Self.isAppBundle(child) { return [child] }
                guard Self.isPlainDirectory(child) else { return [] }
                return Self.children(of: child).filter(Self.isAppBundle)
            }
        }
    }

    /// Whether `url` is an `.app` directly in a root or in a non-bundle first-level subfolder of one.
    func isAllowedAppLocation(_ url: URL) -> Bool {
        let app = url.standardizedFileURL
        guard app.pathExtension.lowercased() == "app" else { return false }
        let parent = app.deletingLastPathComponent().standardizedFileURL
        let rootPaths = Set(roots.map(\.path))
        if rootPaths.contains(parent.path) { return true }
        guard parent.pathExtension.lowercased() != "app", !Self.isSymbolicLink(parent) else { return false }
        return rootPaths.contains(parent.deletingLastPathComponent().standardizedFileURL.path)
    }

    // MARK: File system

    static func isAppBundle(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "app" && isPlainDirectory(url)
    }

    static func isPlainDirectory(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        return values?.isDirectory == true && values?.isSymbolicLink != true
    }

    static func isSymbolicLink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
    }

    private static func children(of directory: URL) -> [URL] {
        let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )
        return (urls ?? []).map(\.standardizedFileURL)
    }

    /// Allocated size of a bundle or folder, without following symbolic links.
    static func allocatedSize(of url: URL) -> Int64 {
        (try? CleanupFileInspector(fileManager: .default).allocatedSize(of: url)) ?? 0
    }

    /// Spotlight's `kMDItemLastUsedDate` only; nil when Spotlight does not know (unknown is not unused).
    public static func spotlightLastUsedDate(of url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }
}

/// Apps running when the snapshot was taken.
struct RunningApplications: Sendable {
    let bundleIdentifiers: Set<String>
    let bundlePaths: [String]

    static func current() async -> RunningApplications {
        await MainActor.run {
            let apps = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }
            return RunningApplications(
                bundleIdentifiers: Set(apps.compactMap(\.bundleIdentifier)),
                bundlePaths: apps.compactMap { $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path }
            )
        }
    }

    /// Whether a running app is this bundle or lives inside it (Simulator inside Xcode, for example).
    func hasApp(at bundle: URL) -> Bool {
        let path = bundle.resolvingSymlinksInPath().standardizedFileURL.path
        return bundlePaths.contains { $0 == path || $0.hasPrefix(path + "/") }
    }
}
