import AppUpdaterCore
import Foundation

/// The 48-app library of the demos (docs/ideas/ui-redesign/pages/applications.html, coverage.html and the
/// Updates page of 3-premium-mac.html): names, bundle ids, versions, sizes and update sources as shown there.
/// Icons are generic generated art (SF Symbol on a gradient), never the vendor's logo.
extension DemoFixtures {
    static let apps: [App] = demoPageApps + longStandingApps + coverageApps

    /// The apps listed on the Applications and Updates demo pages.
    private static let demoPageApps: [App] = [
        app("App Updater", "com.macappupdater.AppUpdater", "2.4.0", "arrow.down.circle.fill", (0x3B8CF0, 0x0A4FB0),
            mb: 38.6, used: 0.01, source: .github),
        app("Bitwarden", "com.bitwarden.desktop", "2024.11.0", "lock.shield.fill", (0x3C8DE8, 0x174A9C),
            mb: 486, used: 0.2, source: .homebrew),
        app("GitHub Desktop", "com.github.GitHubClient", "3.4.12", "cat.fill", (0x8E5BD8, 0x4B2690),
            mb: 402, used: 1, source: .electron),
        app("Google Chrome", "com.google.Chrome", "131.0.6778.86", "globe", (0x34A853, 0x1A73E8),
            mb: 1_380, used: 3, source: .vendor),
        app("Kap", "com.wulkano.kap", "3.6.0", "camera.viewfinder", (0xFF5F6D, 0xA8203A), mb: 212, used: 12),
        app("Little Snitch", "at.obdev.littlesnitch", "6.1.2", "shield.lefthalf.filled", (0x5A6B7D, 0x1F2A36),
            mb: 84.2, used: 0.5, source: .sparkle),
        app("Microsoft Word", "com.microsoft.Word", "16.91", "doc.richtext.fill", (0x41A5EE, 0x185ABD),
            mb: 2_310, used: 9, source: .vendor),
        app("Notion", "notion.id", "4.2.1", "n.square.fill", (0x3A3A3C, 0x111113), mb: 398, used: 0.1, source: .electron),
        app("Parallels Desktop", "com.parallels.desktop.console", "20.1.1", "pause.fill", (0xE5303A, 0x9C1520),
            mb: 1_900, used: 211, source: .vendor),
        app("Postman", "com.postmanlabs.mac", "11.19.0", "paperplane.fill", (0xFF6C37, 0xC8431A),
            mb: 612, used: 2, source: .electron),
        app("Raycast", "com.raycast.macos", "1.86.1", "rays", (0xFF6363, 0xB3202A), mb: 312, used: 0.01, source: .sparkle),
        app("Spotify", "com.spotify.client", "1.2.50.335", "waveform", (0x3BE477, 0x128A3E),
            mb: 342, used: 0.3, source: .vendor),
        App(name: "Steam", bundleID: "com.valvesoftware.steam", version: "4.0", symbol: "gamecontroller.fill",
            colors: (0x2A6FA8, 0x101C2E), megabytes: 1_900, lastUsedDaysAgo: 64, isIntelOnly: true, source: .vendor),
        app("Sublime Text", "com.sublimetext.4", "Build 4189", "s.square.fill", (0xFF9800, 0xC56A00),
            mb: 64, used: 4, source: .sparkle),
        app("Visual Studio Code", "com.microsoft.VSCode", "1.95.1", "chevron.left.forwardslash.chevron.right",
            (0x2AA4F4, 0x0A5BB5), mb: 611, used: 0.02, source: .vendor),
        app("Warp", "dev.warp.Warp-Stable", "2024.11.19", "bolt.horizontal.fill", (0x01A4FF, 0x0B3C6E),
            mb: 286, used: 0.05, source: .sparkle),
        App(name: "Xcode", bundleID: "com.apple.dt.Xcode", version: "16.1", symbol: "hammer.fill",
            colors: (0x1FA2F5, 0x0B5FC0), megabytes: 11_800, lastUsedDaysAgo: 1, isFromAppStore: true, source: .appStore),
        app("zoom.us", "us.zoom.xos", "6.3.0", "video.fill", (0x4A8CFF, 0x1F4FD8), mb: 420, used: 123, source: .vendor),
    ]

    /// Apps the other demo pages (Monitor, Insights, Security, History) refer to by bundle id.
    private static let longStandingApps: [App] = [
        app("Firefox", "org.mozilla.firefox", "133.0", "flame.fill", (0xFF9500, 0xB4237A), mb: 412, used: 0.1, source: .homebrew),
        app("Slack", "com.tinyspeck.slackmacgap", "4.41.105", "number", (0x7B3FA0, 0x3E1150),
            mb: 498, used: 0.05, source: .electron),
        app("Figma", "com.figma.Desktop", "124.4.7", "pencil.and.outline", (0xF24E1E, 0xA259FF),
            mb: 336, used: 1.5, source: .electron),
        app("Docker", "com.docker.docker", "4.36.0", "shippingbox.fill", (0x3AA0F0, 0x1360B8),
            mb: 2_140, used: 0.4, source: .homebrew),
        app("iTerm2", "com.googlecode.iterm2", "3.5.10", "terminal.fill", (0x4A4F57, 0x16181C), mb: 94, used: 0.01, source: .sparkle),
        app("Rectangle", "com.knollsoft.Rectangle", "0.84", "rectangle.split.2x1.fill", (0x6E7BFF, 0x3A2FB8),
            mb: 21, used: 0.01, source: .sparkle),
        app("Obsidian", "md.obsidian", "1.7.7", "diamond.fill", (0x9C6CFF, 0x4B2A9E), mb: 263, used: 0.8, source: .github),
        app("VLC", "org.videolan.vlc", "3.0.21", "play.fill", (0xFF9A1F, 0xE0560B), mb: 182, used: 41, source: .sparkle),
        app("Blender", "org.blenderfoundation.blender", "4.3.0", "cube.transparent.fill", (0xF5792A, 0x265787),
            mb: 1_020, used: 30, source: .homebrew),
        App(name: "Keynote", bundleID: "com.apple.iWork.Keynote", version: "14.2", symbol: "rectangle.on.rectangle.angled.fill",
            colors: (0x3D9BFF, 0x1D5FD1), megabytes: 690, lastUsedDaysAgo: 18, isFromAppStore: true, source: .appStore),
    ]

    /// The rest of the Coverage demo's library.
    private static let coverageApps: [App] = [
        app("AltTab", "com.lwouis.alt-tab-macos", "7.17.0", "rectangle.stack.fill", (0x5AC8FA, 0x2378C8),
            mb: 18, used: 0.01, source: .sparkle),
        app("AlDente", "com.apphousekitchen.aldente-pro", "1.29", "battery.75percent", (0x34C759, 0x1E8A3A),
            mb: 24, used: 0.01, source: .sparkle),
        app("Kindle Classic", "com.amazon.Kindle", "1.40.1", "book.fill", (0x2C3E50, 0x111A24), mb: 186, used: 40, source: .appStore),
        app("DBeaver", "org.jkiss.dbeaver.core.product", "24.3.0", "cylinder.split.1x2.fill", (0x8C6A4F, 0x4A3526),
            mb: 512, used: 5, source: .homebrew),
        app("Android Studio", "com.google.android.studio", "2024.2.1", "hammer.circle.fill", (0x3DDC84, 0x0F7A45),
            mb: 2_840, used: 21, source: .homebrew),
        app("DataGrip", "com.jetbrains.datagrip", "2024.3", "server.rack", (0x22D88F, 0x9775F8), mb: 1_090, used: 8, source: .homebrew),
        app("Termius", "com.termius-dmg.mac", "9.8.4", "terminal", (0x2B2F3A, 0x101218), mb: 352, used: 0.6, source: .homebrew),
        app("AdGuard", "com.adguard.mac.adguard", "2.16.1", "checkmark.shield.fill", (0x68BC71, 0x2E7D32),
            mb: 196, used: 0.01, source: .homebrew),
        app("Microsoft Excel", "com.microsoft.Excel", "16.91", "tablecells.fill", (0x33C481, 0x107C41),
            mb: 2_040, used: 14, source: .vendor),
        app("Microsoft Outlook", "com.microsoft.Outlook", "16.91", "envelope.fill", (0x28A8EA, 0x0364B8),
            mb: 2_150, used: 0.2, source: .vendor),
        app("MenuMeters", "com.yujitach.MenuMeters", "2.1.6.1", "gauge.with.dots.needle.33percent", (0x8E8E93, 0x48484A),
            mb: 8, used: 0.01, source: .github),
        App(name: "GarageBand", bundleID: "com.apple.garageband10", version: "10.4.11", symbol: "guitars.fill",
            colors: (0xFF9F0A, 0xC24E00), megabytes: 6_900, lastUsedDaysAgo: 381, isFromAppStore: true, source: .appStore),
        app("Audacity", "org.audacityteam.audacity", "2.4.2", "waveform.path", (0x2F6FE0, 0xE8A23A), mb: 94, used: 20, source: .homebrew),
        app("Kiri", "app.kiri.desktop", "2.3.0", "scribble", (0xFFB547, 0xD9661F), mb: 184, used: 7),
        app("Sideloadly", "io.sideloadly.sideloadly", "0.60.0", "iphone", (0x6D7BFF, 0x2F37A8), mb: 62, used: 30),
        app("Remote Desktop Manager", "com.devolutions.remotedesktopmanager", "2024.3.12", "display.2", (0xE8483C, 0x8E1D16),
            mb: 412, used: 3),
        app("Logi Options+", "com.logi.optionsplus", "1.84", "computermouse.fill", (0x00B8FC, 0x006A99), mb: 618, used: 0.01),
        app("OneDrive", "com.microsoft.OneDrive", "24.211", "cloud.fill", (0x3AA4F8, 0x0F62C4), mb: 356, used: 0.01),
        app("SoapUI", "com.smartbear.soapui", "5.10.0", "drop.fill", (0x8ACB4A, 0x3F7F1E), mb: 344, used: 26),
        app("LM Studio", "ai.elementlabs.lmstudio", "0.3.5", "cpu", (0x6B6BFF, 0x26267A), mb: 498, used: 2, source: .homebrew),
    ]

    private static func app(
        _ name: String, _ bundleID: String, _ version: String, _ symbol: String, _ colors: (UInt32, UInt32),
        mb: Double, used: Double, source: UpdateSourceKind? = nil
    ) -> App {
        App(name: name, bundleID: bundleID, version: version, symbol: symbol, colors: colors,
            megabytes: mb, lastUsedDaysAgo: used, source: source)
    }
}
