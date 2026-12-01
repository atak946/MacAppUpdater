import Foundation

/// Apps that only appear in the demo's update history (no longer in the library), so History rows
/// still get generic demo icons instead of an empty placeholder. Never installed apps of the stage.
/// Empty now that every app in the history fixtures is part of the 48-app library.
enum DemoIconOnlyApps {
    static let apps: [DemoFixtures.App] = []

    /// Bundle URL per bundle id, filled by `DemoBundles.make(in:)`; empty outside renders.
    @MainActor static var bundleURLs: [String: URL] = [:]
}
