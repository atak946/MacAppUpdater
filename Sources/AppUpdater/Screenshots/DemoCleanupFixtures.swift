import Foundation
import MaintenanceCore

/// Cleanup demo data, mirroring docs/ideas/ui-redesign/pages/cleanup.html: 13 categories, apps from the
/// demo fixtures standing in for apps they don't have.
enum DemoCleanupFixtures {
    private static let day: TimeInterval = 86_400

    private struct Entry {
        let path: String
        let name: String
        let megabytes: Double
        let daysAgo: Double
        var owner: String?
    }

    private static let entries: [(CleanupCategory, [Entry])] = [
        (.xcodeDerivedData, [
            Entry(path: "Library/Developer/Xcode/DerivedData/MacAppUpdater-bxqt", name: "MacAppUpdater", megabytes: 6_240, daysAgo: 1),
            Entry(path: "Library/Developer/Xcode/DerivedData/NotchHub-dfkq", name: "NotchHub", megabytes: 3_050, daysAgo: 4),
            Entry(path: "Library/Developer/Xcode/DerivedData/Playground-ghzr", name: "Playground", megabytes: 410, daysAgo: 60),
        ]),
        (.userCaches, [
            Entry(path: "Library/Caches/Google/Chrome", name: "Google Chrome", megabytes: 1_240, daysAgo: 0, owner: "com.google.Chrome"),
            Entry(path: "Library/Caches/com.spotify.client", name: "Spotify", megabytes: 980, daysAgo: 0, owner: "com.spotify.client"),
            Entry(path: "Library/Caches/md.obsidian", name: "Obsidian", megabytes: 610, daysAgo: 1, owner: "md.obsidian"),
            Entry(path: "Library/Caches/com.figma.Desktop", name: "Figma", megabytes: 420, daysAgo: 3, owner: "com.figma.Desktop"),
            Entry(path: "Library/Caches/com.microsoft.VSCode.ShipIt", name: "Visual Studio Code", megabytes: 380, daysAgo: 0, owner: "com.microsoft.VSCode"),
            Entry(path: "Library/Caches/com.knollsoft.Rectangle", name: "Rectangle", megabytes: 150, daysAgo: 0, owner: "com.knollsoft.Rectangle"),
            Entry(path: "Library/Caches/com.tinyspeck.slackmacgap", name: "Slack", megabytes: 120, daysAgo: 2, owner: "com.tinyspeck.slackmacgap"),
        ]),
        (.packageManagerCaches, [
            Entry(path: "Library/Caches/Homebrew", name: "Homebrew", megabytes: 1_310, daysAgo: 2),
            Entry(path: ".npm/_cacache", name: "npm", megabytes: 1_150, daysAgo: 6),
            Entry(path: ".gradle/caches", name: "Gradle", megabytes: 440, daysAgo: 45),
        ]),
        (.logs, [
            Entry(path: "Library/Logs/DiagnosticReports", name: "Diagnostic Reports", megabytes: 1_640, daysAgo: 9),
            Entry(path: "Library/Logs/JetBrains", name: "JetBrains", megabytes: 720, daysAgo: 14),
            Entry(path: "Library/Logs/Docker", name: "Docker", megabytes: 440, daysAgo: 21),
        ]),
        (.trash, [
            Entry(path: ".Trash/Old Project", name: "Old Project", megabytes: 1_860, daysAgo: 20),
            Entry(path: ".Trash/Screen Recording 2026-10-02.mov", name: "Screen Recording 2026-10-02.mov", megabytes: 1_140, daysAgo: 60),
        ]),
        (.simulatorCaches, [
            Entry(path: "Library/Developer/CoreSimulator/Caches", name: "CoreSimulator caches", megabytes: 520, daysAgo: 5),
            Entry(path: "Library/Developer/CoreSimulator/Devices/4F1C", name: "iPhone 15 Pro (iOS 17.5) — unavailable", megabytes: 180, daysAgo: 180),
        ]),
        (.deviceSupport, [
            Entry(path: "Library/Developer/Xcode/iOS DeviceSupport/17.5 (21F79)", name: "iOS 17.5 (21F79)", megabytes: 4_100, daysAgo: 120),
            Entry(path: "Library/Developer/Xcode/iOS DeviceSupport/18.0 (22A3354)", name: "iOS 18.0 (22A3354)", megabytes: 3_800, daysAgo: 30),
        ]),
        (.oldInstallers, [
            Entry(path: "Downloads/Xcode_16.dmg", name: "Xcode_16.dmg", megabytes: 3_400, daysAgo: 210),
            Entry(path: "Downloads/Docker.dmg", name: "Docker.dmg", megabytes: 1_120, daysAgo: 95),
            Entry(path: "Downloads/Figma.dmg", name: "Figma.dmg", megabytes: 1_000, daysAgo: 150),
            Entry(path: "Downloads/Blender-4.2.dmg", name: "Blender-4.2.dmg", megabytes: 410, daysAgo: 42),
            Entry(path: "Downloads/Zoom.pkg", name: "Zoom.pkg", megabytes: 190, daysAgo: 240),
        ]),
        (.largeOldFiles, [
            Entry(path: "ubuntu-24.04-desktop-arm64.iso", name: "ubuntu-24.04-desktop-arm64.iso", megabytes: 3_200, daysAgo: 240),
        ]),
        (.xcodeArchives, [
            Entry(path: "Library/Developer/Xcode/Archives/2026-08-14", name: "MacAppUpdater 2.1.0", megabytes: 1_180, daysAgo: 108),
            Entry(path: "Library/Developer/Xcode/Archives/2026-06-02", name: "MacAppUpdater 2.0.0", megabytes: 1_120, daysAgo: 180),
        ]),
        (.claudeLeftovers, [
            Entry(path: "Library/Application Support/Claude/vm/rootfs.img", name: "Cowork VM image", megabytes: 1_420, daysAgo: 21),
            Entry(path: ".local/share/claude/versions", name: "Claude Code 2.0.14, 2.0.21", megabytes: 380, daysAgo: 30),
        ]),
        (.updateBackups, [
            Entry(path: "Library/Application Support/App Updater/Backups/us.zoom.xos/6.2.11", name: "Zoom 6.2.11", megabytes: 410, daysAgo: 1),
            Entry(path: "Library/Application Support/App Updater/Backups/com.tinyspeck.slackmacgap/4.40.120", name: "Slack 4.40.120", megabytes: 700, daysAgo: 4),
        ]),
        (.removedAppLeftovers, [
            Entry(path: "Library/Application Support/com.docker.docker", name: "Application Support", megabytes: 620, daysAgo: 90, owner: "com.docker.docker"),
            Entry(path: "Library/Preferences/com.docker.docker.plist", name: "com.docker.docker.plist", megabytes: 0.02, daysAgo: 90, owner: "com.docker.docker"),
            Entry(path: "Library/Application Support/Evernote", name: "Application Support", megabytes: 260, daysAgo: 400, owner: "com.evernote.Evernote"),
            Entry(path: "Library/Caches/com.evernote.Evernote", name: "Caches", megabytes: 20, daysAgo: 400, owner: "com.evernote.Evernote"),
        ]),
    ]

    static func report(home: URL, now: Date) -> CleanupScanReport {
        let groups = entries.map { category, list in
            CleanupGroup(category: category, items: list.map { item($0, category, home: home, now: now) })
        }
        return CleanupScanReport(groups: groups.sorted { $0.totalSize > $1.totalSize }, scannedAt: now.addingTimeInterval(-120))
    }

    private static func item(_ entry: Entry, _ category: CleanupCategory, home: URL, now: Date) -> CleanupItem {
        let date = now.addingTimeInterval(-entry.daysAgo * day - 3_600)
        let usesModified: Set<CleanupCategory> = [.xcodeDerivedData, .logs, .trash, .simulatorCaches, .removedAppLeftovers, .xcodeArchives, .updateBackups]
        return CleanupItem(
            url: home.appendingPathComponent(entry.path), category: category, displayName: entry.name,
            sizeInBytes: Int64(entry.megabytes * 1_000_000),
            lastAccessed: usesModified.contains(category) ? nil : date,
            ownerBundleIdentifier: entry.owner,
            lastModified: usesModified.contains(category) ? date : nil
        )
    }
}
