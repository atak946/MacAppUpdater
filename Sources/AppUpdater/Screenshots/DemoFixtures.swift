import AppUpdaterCore
import Foundation
import MaintenanceCore

/// Made-up library for the README screenshots, mirroring the demos (the app list lives in
/// `DemoFixtures+Library.swift`). Nothing here is read from the machine; bundle URLs point into the
/// throwaway demo folder.
enum DemoFixtures {
    struct App {
        let name: String
        let bundleID: String
        let version: String
        /// Icon art: SF Symbol and two gradient colors (hex RGB). Generic, never the vendor's logo.
        let symbol: String
        let colors: (UInt32, UInt32)
        let megabytes: Double
        let lastUsedDaysAgo: Double
        var isIntelOnly = false
        var isFromAppStore = false
        /// Source the check matches when there is no update; nil for apps no source knows.
        var source: UpdateSourceKind?
    }

    struct Update {
        let bundleID: String
        let newVersion: String
        let source: UpdateSourceKind
        let downloadMegabytes: Double
        let publishedDaysAgo: Double
        var notes: ReleaseNotes?
        var minimumSystemVersion: String?
        /// Download file extension; "pkg" installs through Installer (admin password).
        var fileExtension = "dmg"
    }

    /// The fictional CVE the security-flagged update fixes.
    static let securityCVE = "CVE-2026-11742"
    /// macOS version the compatibility checks compare against, fixed so the host never shows.
    static let systemVersion = "15.1"

    /// The Updates page of the demo: Chrome's security fix, 7 ready to install (710 MB), 2 that need
    /// the user (1.6 GB). With the four formulae below the demo counts 14 updates.
    static let updates: [Update] = [
        Update(bundleID: "com.google.Chrome", newVersion: "131.0.6778.108", source: .vendor,
               downloadMegabytes: 128, publishedDaysAgo: 0.1,
               notes: .markdown("""
               - Fixes \(securityCVE), a type confusion in V8 that Google says is exploited in the wild.
               - Fixes 2 further high-severity issues in Media and Skia.
               - Tabs restored after a crash keep their scroll position.
               """)),
        Update(bundleID: "com.microsoft.VSCode", newVersion: "1.95.3", source: .vendor,
               downloadMegabytes: 104, publishedDaysAgo: 2),
        Update(bundleID: "com.raycast.macos", newVersion: "1.87.0", source: .sparkle,
               downloadMegabytes: 48, publishedDaysAgo: 4,
               notes: .markdown("""
               - AI Commands can run on the file selected in Finder.
               - Clipboard History keeps pinned items across restarts.
               - Faster window switching with many Spaces.
               """)),
        Update(bundleID: "notion.id", newVersion: "4.3.0", source: .electron,
               downloadMegabytes: 92, publishedDaysAgo: 1),
        Update(bundleID: "com.spotify.client", newVersion: "1.2.52.442", source: .vendor,
               downloadMegabytes: 96, publishedDaysAgo: 3),
        Update(bundleID: "com.postmanlabs.mac", newVersion: "11.20.1", source: .electron,
               downloadMegabytes: 186, publishedDaysAgo: 8),
        Update(bundleID: "dev.warp.Warp-Stable", newVersion: "2024.11.26", source: .sparkle,
               downloadMegabytes: 72, publishedDaysAgo: 5),
        Update(bundleID: "com.bitwarden.desktop", newVersion: "2024.11.2", source: .homebrew,
               downloadMegabytes: 112, publishedDaysAgo: 9),
        // Needs you: Microsoft AutoUpdate owns Word (`DemoVendorDetector`); Parallels ships a .pkg.
        // Word's size rounds the section to the demo's 1.6 GB (the demo row says 1.1 GB).
        Update(bundleID: "com.microsoft.Word", newVersion: "16.92", source: .vendor,
               downloadMegabytes: 1_188, publishedDaysAgo: 2),
        Update(bundleID: "com.parallels.desktop.console", newVersion: "20.1.2", source: .vendor,
               downloadMegabytes: 412, publishedDaysAgo: 6, fileExtension: "pkg"),
    ]

    /// Applications page: apps no source recognises (status "Unknown").
    static let untrackedBundleIDs: Set<String> = [
        "com.wulkano.kap", "app.kiri.desktop", "io.sideloadly.sideloadly",
        "com.devolutions.remotedesktopmanager", "com.logi.optionsplus", "com.microsoft.OneDrive",
    ]

    /// Applications page: apps whose check threw, with the source that still matched (if any).
    static let failedChecks: [String: (fallback: UpdateSourceKind?, errors: [String])] = [
        "at.obdev.littlesnitch": (.sparkle, ["sparkle: The feed at obdev.at returned HTTP 503."]),
        "com.valvesoftware.steam": (.vendor, ["vendor: steampowered.com didn\u{2019}t answer within 20 seconds."]),
        "com.smartbear.soapui": (nil, ["vendor: soapui.org/downloads/latest returned 404 Not Found"]),
        "ai.elementlabs.lmstudio": (.homebrew, ["electron: Timed out after 15 s waiting for releases.lmstudio.ai"]),
    ]

    /// The source an app without an update still matched (Applications "Source" column).
    static func source(for bundleID: String) -> UpdateSourceKind? {
        apps.first { $0.bundleID == bundleID }?.source
    }

    /// The short list in the menu bar panel shot.
    static let menuBarUpdateIDs: Set<String> = ["com.raycast.macos", "notion.id", "com.spotify.client"]

    /// Recently installed updates for the Overview "Recent" card.
    static func history(now: Date) -> [UpdateHistoryEntry] {
        let hour: TimeInterval = 3600
        return [
            entry("com.spotify.client", "Spotify", "1.2.46", "1.2.47", .homebrew, now - 3 * hour),
            entry("us.zoom.xos", "Zoom", "6.2.3", "6.2.5", .vendor, now - 26 * hour),
            entry("md.obsidian", "Obsidian", "1.7.2", "1.7.4", .github, now - 50 * hour),
            entry("com.google.Chrome", "Google Chrome", "131.0.6778.69", "131.0.6778.86", .vendor, now - 74 * hour),
            entry("org.videolan.vlc", "VLC", "3.0.20", "3.0.21", .sparkle, now - 120 * hour),
        ]
    }

    private static func entry(
        _ bundleID: String, _ name: String, _ from: String, _ to: String, _ source: UpdateSourceKind, _ date: Date
    ) -> UpdateHistoryEntry {
        UpdateHistoryEntry(
            bundleID: bundleID, appName: name, fromVersion: from, toVersion: to,
            source: source, date: date, outcome: .succeeded
        )
    }

    static let formulae: [OutdatedFormula] = [
        OutdatedFormula(name: "git", installedVersions: ["2.47.0"], currentVersion: "2.47.1", pinned: false),
        OutdatedFormula(name: "node", installedVersions: ["23.1.0"], currentVersion: "23.3.0", pinned: false),
        OutdatedFormula(name: "python@3.13", installedVersions: ["3.13.0"], currentVersion: "3.13.1", pinned: false),
        OutdatedFormula(name: "ffmpeg", installedVersions: ["7.1"], currentVersion: "7.1_3", pinned: false),
    ]

    // MARK: Cleanup

    /// Junk under the current home folder; the page shows parents as `~/…`, so no user name appears.
    static func cleanupReport(home: URL, now: Date) -> CleanupScanReport {
        DemoCleanupFixtures.report(home: home, now: now)
    }
}

extension DemoFixtures.App {
    var bundleFolderName: String { "\(name).app" }
}
