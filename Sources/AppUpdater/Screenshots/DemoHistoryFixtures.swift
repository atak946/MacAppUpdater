import AppUpdaterCore
import Foundation

/// The History page's events from docs/ideas/ui-redesign/pages/history.html: the five listed days,
/// the 30-day activity behind the chart (41 events) and older events back to August (126 in all).
enum DemoHistoryFixtures {
    private struct Event {
        let bundleID: String
        let name: String
        let from: String
        let to: String
        let source: UpdateSourceKind?
        let hour: Int
        let minute: Int
        var outcome: UpdateHistoryEntry.Outcome = .succeeded
        /// Demo `mb` (decimal megabytes) and `took` (seconds).
        var megabytes: Int?
        var seconds: Int?
        var hasNotes = false
    }

    /// The demo's "What changed" bullets, shown for listed installs.
    private static let highlights = [
        "Faster start-up on Apple silicon.",
        "Fixes a crash when reopening a closed window.",
    ]

    static func entries(now: Date, calendar: Calendar = .current) -> [UpdateHistoryEntry] {
        let today = calendar.startOfDay(for: now)
        func at(_ daysAgo: Int, _ event: Event) -> UpdateHistoryEntry {
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            let date = calendar.date(bySettingHour: event.hour, minute: event.minute, second: 0, of: day) ?? day
            return UpdateHistoryEntry(
                bundleID: event.bundleID, appName: event.name, fromVersion: event.from, toVersion: event.to,
                source: event.source, date: date, outcome: event.outcome,
                downloadBytes: event.megabytes.map { Int64($0) * 1_000_000 },
                duration: event.seconds.map(TimeInterval.init),
                releaseNotesURL: event.hasNotes ? URL(string: "https://example.com/\(event.bundleID)/releases") : nil,
                releaseHighlights: event.hasNotes ? highlights : nil
            )
        }
        let listed = listedDays.flatMap { daysAgo, events in events.map { at(daysAgo, $0) } }
        return (listed + filler(at: at)).sorted { $0.date > $1.date }
    }

    /// Days ago → events, as listed on the demo page (today is "Tuesday, December 1").
    private static let listedDays: [(Int, [Event])] = [
        (0, [
            Event(bundleID: "com.postmanlabs.mac", name: "Postman", from: "11.19.0", to: "11.20.1", source: .electron,
                  hour: 9, minute: 40, outcome: .failed(message: "Checksum mismatch · download discarded"), megabytes: 186),
            Event(bundleID: "com.macappupdater.AppUpdater", name: "App Updater", from: "2.3.1", to: "2.4.0",
                  source: .sparkle, hour: 8, minute: 2, megabytes: 14, seconds: 9, hasNotes: true),
            Event(bundleID: "com.termius-dmg.mac", name: "Termius", from: "9.8.2", to: "9.8.4", source: .homebrew, hour: 7, minute: 58, megabytes: 128, seconds: 21, hasNotes: true),
        ]),
        (1, [
            Event(bundleID: "us.zoom.xos", name: "Zoom", from: "6.2.11", to: "6.3.0", source: .vendor, hour: 18, minute: 21, megabytes: 92, seconds: 14, hasNotes: true),
            Event(bundleID: "com.google.Chrome", name: "Google Chrome", from: "131.0.6778.69", to: "131.0.6778.86",
                  source: .vendor, hour: 10, minute: 4, megabytes: 126, seconds: 17, hasNotes: true),
            Event(bundleID: "org.jkiss.dbeaver.core.product", name: "DBeaver", from: "24.2.5", to: "24.3.0",
                  source: .homebrew, hour: 10, minute: 3, megabytes: 118, seconds: 26, hasNotes: true),
            Event(bundleID: "com.parallels.desktop.console", name: "Parallels Desktop", from: "20.1.1", to: "20.1.2",
                  source: .vendor, hour: 9, minute: 12, outcome: .failed(message: "Password prompt was cancelled"), megabytes: 412),
        ]),
        (3, [
            Event(bundleID: "com.sublimetext.4", name: "Sublime Text", from: "Build 4180", to: "Build 4189",
                  source: .vendor, hour: 21, minute: 40, megabytes: 34, seconds: 6, hasNotes: true),
            Event(bundleID: "notion.id", name: "Notion", from: "4.3.0", to: "4.2.1", source: nil,
                  hour: 16, minute: 5, outcome: .rolledBack),
            Event(bundleID: "notion.id", name: "Notion", from: "4.2.1", to: "4.3.0", source: .electron, hour: 11, minute: 30, megabytes: 92, seconds: 12, hasNotes: true),
            Event(bundleID: "com.raycast.macos", name: "Raycast", from: "1.86.0", to: "1.86.1", source: .sparkle, hour: 9, minute: 15, megabytes: 47, seconds: 8, hasNotes: true),
        ]),
        (4, [
            Event(bundleID: "com.github.GitHubClient", name: "GitHub Desktop", from: "3.4.9", to: "3.4.12",
                  source: .electron, hour: 14, minute: 22, megabytes: 141, seconds: 19, hasNotes: true),
            Event(bundleID: "com.microsoft.VSCode", name: "Visual Studio Code", from: "1.95.0", to: "1.95.1",
                  source: .electron, hour: 14, minute: 20, megabytes: 104, seconds: 15, hasNotes: true),
            Event(bundleID: "org.blenderfoundation.blender", name: "Blender", from: "4.2.3", to: "4.3.0",
                  source: .homebrew, hour: 9, minute: 1, megabytes: 388, seconds: 48, hasNotes: true),
        ]),
        (5, [
            Event(bundleID: "com.apple.dt.Xcode", name: "Xcode", from: "16.1", to: "16.2", source: .appStore, hour: 20, minute: 10, seconds: 360, hasNotes: true),
            Event(bundleID: "com.lwouis.alt-tab-macos", name: "AltTab", from: "7.16.0", to: "7.17.0", source: .sparkle, hour: 12, minute: 44, megabytes: 9, seconds: 4, hasNotes: true),
            Event(bundleID: "com.apphousekitchen.aldente-pro", name: "AlDente", from: "1.28.6", to: "1.29",
                  source: .sparkle, hour: 12, minute: 43, megabytes: 22, seconds: 5, hasNotes: true),
        ]),
    ]

    /// Successful updates per day for days 29…6 ago (the demo's `EARLY`), then older history.
    private static let earlyActivity = [1, 0, 2, 1, 0, 3, 1, 0, 1, 2, 0, 1, 1, 0, 2, 1, 0, 1, 3, 0, 1, 2, 0, 1]
    private static let olderCount = 85

    private static let rotation: [(String, String, UpdateSourceKind)] = [
        ("org.mozilla.firefox", "Firefox", .homebrew),
        ("com.tinyspeck.slackmacgap", "Slack", .electron),
        ("com.spotify.client", "Spotify", .homebrew),
        ("md.obsidian", "Obsidian", .github),
        ("com.figma.Desktop", "Figma", .electron),
        ("com.googlecode.iterm2", "iTerm2", .sparkle),
        ("com.knollsoft.Rectangle", "Rectangle", .sparkle),
        ("org.videolan.vlc", "VLC", .sparkle),
    ]

    private static func filler(at: (Int, Event) -> UpdateHistoryEntry) -> [UpdateHistoryEntry] {
        var result: [UpdateHistoryEntry] = []
        var serial = 0
        func next(hour: Int) -> Event {
            let (id, name, source) = rotation[serial % rotation.count]
            serial += 1
            // 60 + 23 × 49 MB on top of the listed days make the card's "3.1 GB downloaded".
            return Event(
                bundleID: id, name: name, from: "1.\(serial)", to: "1.\(serial + 1)", source: source,
                hour: hour, minute: 15, megabytes: serial == 1 ? 60 : 49, seconds: 10
            )
        }
        for (index, count) in earlyActivity.enumerated() {
            for slot in 0..<count { result.append(at(29 - index, next(hour: 10 + slot * 3))) }
        }
        // August to October: roughly one a day before the 30-day window.
        for index in 0..<olderCount { result.append(at(31 + index, next(hour: 11))) }
        return result
    }
}
