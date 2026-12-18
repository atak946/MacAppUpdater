import Foundation

/// The parts of a launchd job plist that tell which app it belongs to.
struct LaunchJobOwnership: Equatable {
    let label: String
    /// `Program`, or the first `ProgramArguments` entry.
    let program: String?

    static func read(at url: URL) -> LaunchJobOwnership? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let label = plist["Label"] as? String, !label.isEmpty
        else { return nil }
        let program = plist["Program"] as? String ?? (plist["ProgramArguments"] as? [String])?.first
        return LaunchJobOwnership(label: label, program: program)
    }

    /// The job belongs to the app when its label is the bundle identifier. With the app's bundle known,
    /// a reverse-DNS child label also counts, and so does a program inside the bundle: helpers and
    /// updaters often use other labels. Without it (removed apps), only the exact label matches.
    func belongs(toBundleIdentifier id: String, appURL: URL?) -> Bool {
        if label == id { return true }
        guard let appURL else { return false }
        if label.hasPrefix("\(id).") { return true }
        guard let program, program.hasPrefix("/") else { return false }
        let bundlePath = appURL.standardizedFileURL.path
        guard bundlePath.lowercased().hasSuffix(".app") else { return false }
        return URL(fileURLWithPath: program).standardizedFileURL.path.hasPrefix(bundlePath + "/")
    }
}

extension LeftoverRules {
    /// System-wide launchd folders inside `/Library`. Their plists are owned by root, so trashing
    /// one needs an administrator password; the job is unloaded first.
    enum SystemFolder: String, CaseIterable, Sendable {
        case launchAgents = "LaunchAgents"
        case launchDaemons = "LaunchDaemons"

        var kind: LeftoverItem.Kind {
            switch self {
            case .launchAgents: .launchAgent
            case .launchDaemons: .launchDaemon
            }
        }
    }

    static func isLaunchJobFileName(_ name: String) -> Bool {
        isSafeComponent(name) && name.hasSuffix(".plist") && name.count > ".plist".count
    }
}
