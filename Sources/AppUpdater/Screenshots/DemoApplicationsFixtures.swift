import AppKit
import AppUpdaterCore
import SwiftUI

/// The Applications page's uninstall sheet from docs/ideas/ui-redesign/pages/applications.html (`LEFT`):
/// Spotify with eight exact leftovers and two possible ones. Nothing is ever moved to the Trash.
@MainActor
enum DemoApplicationsFixtures {
    private typealias Leftover = (LeftoverItem.Kind, String, Double)

    private static let exact: [Leftover] = [
        (.applicationSupport, "Library/Application Support/Spotify", 812),
        (.caches, "Library/Caches/com.spotify.client", 236),
        (.webKit, "Library/WebKit/com.spotify.client", 18.4),
        (.logs, "Library/Logs/Spotify", 3.1),
        (.httpStorage, "Library/HTTPStorages/com.spotify.client", 1.2),
        (.savedState, "Library/Saved Application State/com.spotify.client.savedState", 0.096),
        (.preferences, "Library/Preferences/com.spotify.client.plist", 0.014),
        (.launchAgent, "Library/LaunchAgents/com.spotify.webhelper.plist", 0.004),
    ]
    private static let possible: [Leftover] = [
        (.caches, "Library/Caches/SpotifyInstaller", 88),
        (.applicationSupport, "Library/Application Support/Spotify Helper", 2.4),
    ]

    static func uninstallSheet(stage: DemoStage) -> AnyView {
        guard let app = stage.apps.first(where: { $0.bundleIdentifier == "com.spotify.client" }) else {
            return AnyView(EmptyView())
        }
        let plan = plan(for: app)
        return AnyView(UninstallSheet(
            app: app,
            icon: NSWorkspace.shared.icon(forFile: app.url.path),
            scan: { plan },
            uninstall: { _, _ in throw CancellationError() },
            quitApp: {},
            checkRunning: { true }
        ))
    }

    private static func plan(for app: InstalledApp) -> UninstallPlan {
        let home = FileManager.default.homeDirectoryForCurrentUser
        func item(_ leftover: Leftover, _ confidence: LeftoverItem.Confidence) -> LeftoverItem {
            LeftoverItem(
                url: home.appendingPathComponent(leftover.1), kind: leftover.0,
                sizeInBytes: Int64(leftover.2 * 1_000_000), confidence: confidence
            )
        }
        return UninstallPlan(
            app: app,
            bundle: LeftoverItem(
                url: URL(fileURLWithPath: "/Applications/Spotify.app"), kind: .appBundle,
                sizeInBytes: 342_000_000, confidence: .exact
            ),
            leftovers: exact.map { item($0, .exact) } + possible.map { item($0, .possible) },
            integrity: BundleIntegrity(teamIdentifier: "2FNC3A47ZF", signatureProblem: nil, duplicateBundles: [])
        )
    }

    /// Demo `#sheet-missing`: 6 of the 52 apps in a Brewfile aren't on this Mac.
    static func missingAppsSheet() -> AnyView {
        let missing = [
            MigrationEntry(bundleIdentifier: "com.figma.Desktop", name: "Figma", version: nil, source: .homebrew, caskToken: "figma"),
            MigrationEntry(bundleIdentifier: "com.linear", name: "Linear", version: nil, source: .homebrew, caskToken: "linear-linear"),
            MigrationEntry(bundleIdentifier: "com.1password.1password", name: "1Password", version: nil, source: .homebrew, caskToken: "1password"),
            MigrationEntry(bundleIdentifier: "com.culturedcode.ThingsMac", name: "Things 3", version: nil, source: .appStore, appStoreID: 904_280_696),
            MigrationEntry(bundleIdentifier: "com.pixelmatorteam.pixelmator.x", name: "Pixelmator Pro", version: nil, source: .appStore, appStoreID: 1_289_583_905),
            MigrationEntry(bundleIdentifier: "com.captureone.captureone16", name: "Capture One", version: nil, source: .manual),
        ]
        let present = (0..<46).map { index in
            MigrationEntry(bundleIdentifier: "demo.app.\(index)", name: "App \(index)", version: nil, source: .manual)
        }
        let result = MigrationModel.ImportResult(
            fileURL: URL(fileURLWithPath: "/Users/demo/Desktop/Brewfile"),
            manifest: MigrationManifest(apps: missing + present),
            missing: missing
        )
        return AnyView(MigrationImportSheet(result: result))
    }
}
