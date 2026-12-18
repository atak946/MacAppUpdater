import Foundation

/// A launchd job plist that sits directly in one of the launchd folders, with the domain it loads in.
/// Removing such a plist leaves the job running until logout or restart, so it is unloaded first.
public struct LaunchdJobLocation: Sendable, Equatable {
    public let plist: URL
    /// `system` for daemons, `gui/<uid>` for agents.
    public let domain: String
    /// Whether unloading needs root (system daemons).
    public let isSystemDomain: Bool

    private static let systemDaemons = "/Library/LaunchDaemons"
    private static let systemAgents = "/Library/LaunchAgents"

    /// Nil when `url` is not a `.plist` directly inside a launchd folder.
    public init?(plist url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser, uid: uid_t = getuid()) {
        let url = url.standardizedFileURL
        guard url.pathExtension == "plist" else { return nil }
        let folder = url.deletingLastPathComponent().path
        let userAgents = home.standardizedFileURL.appendingPathComponent("Library/LaunchAgents").path
        switch folder {
        case Self.systemDaemons:
            domain = "system"
            isSystemDomain = true
        case Self.systemAgents, userAgents:
            domain = "gui/\(uid)"
            isSystemDomain = false
        default:
            return nil
        }
        plist = url
    }
}
