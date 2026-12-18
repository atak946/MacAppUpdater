import AppKit
import Foundation

/// Lowercased names that identify the apps running right now, used to leave their caches alone.
enum RunningApplicationNames {
    /// Returns the lowercased identifying names of every running app. Called once per scan.
    typealias Provider = @Sendable () -> Set<String>

    /// Production provider backed by `NSWorkspace`.
    static let live: Provider = {
        Set(NSWorkspace.shared.runningApplications.flatMap { app in
            names(
                localizedName: app.localizedName,
                bundleIdentifier: app.bundleIdentifier,
                executableName: app.executableURL?.lastPathComponent
            )
        })
    }

    /// Localized name, bundle identifier, its last component and executable name, lowercased.
    static func names(localizedName: String?, bundleIdentifier: String?, executableName: String?) -> [String] {
        let lastComponent = bundleIdentifier?.split(separator: ".").last.map(String.init)
        return [localizedName, bundleIdentifier, lastComponent, executableName]
            .compactMap { $0?.lowercased() }
            .filter { !$0.isEmpty }
    }
}
