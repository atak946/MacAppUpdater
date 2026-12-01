import Foundation
import MaintenanceCore

/// Startup Items demo data, mirroring docs/ideas/ui-redesign/pages/startup.html: eleven third-party jobs
/// (one unsigned helper, one whose program is gone, two switched off), five of Apple's own and three
/// login items. Apps without a demo bundle (GitHub Desktop, Parallels, Raycast) fall back to the glyph.
enum DemoStartupFixtures {
    private struct Job {
        let label: String
        let kind: StartupItemKind
        let plist: String
        let program: String
        var appBundleID: String?
        var appName: String?
        var signer: String?
        var teamID: String?
        var isSigned = true
        var isMissing = false
        var isApple = false
        var isEnabled = true
        var runAtLoad = true
        var keepAlive = false
        var interval: Int?
    }

    private static let home = "/Users/demo"

    private static let jobs: [Job] = [
        Job(label: "com.adobe.ARMDCHelper.cc24aef4a1b90ed56a725c38014c95072f92651fb65e1bf9c8e43c37a23d420d", kind: .globalAgent,
            plist: "/Library/LaunchAgents/com.adobe.ARMDCHelper.cc24aef4a1b9.plist",
            program: "/Library/Application Support/Adobe/ARMDC/Application/ARMDCHelper",
            appName: "Adobe Acrobat", isSigned: false, keepAlive: true),
        Job(label: "com.docker.vmnetd", kind: .daemon, plist: "/Library/LaunchDaemons/com.docker.vmnetd.plist",
            program: "/Library/PrivilegedHelperTools/com.docker.vmnetd",
            appName: "Docker", signer: "Docker Inc", teamID: "9BNSXJN65R", keepAlive: true),
        Job(label: "com.github.GitHubClient.ShipIt", kind: .userAgent,
            plist: "~/Library/LaunchAgents/com.github.GitHubClient.ShipIt.plist",
            program: "/Applications/GitHub Desktop.app/Contents/Frameworks/Squirrel.framework/Resources/ShipIt",
            appName: "GitHub Desktop", signer: "GitHub", teamID: "VEKTX9H2N7", isEnabled: false, runAtLoad: false),
        Job(label: "com.google.GoogleUpdater.wake", kind: .userAgent,
            plist: "~/Library/LaunchAgents/com.google.GoogleUpdater.wake.plist",
            program: "~/Library/Application Support/Google/GoogleUpdater/Current/GoogleUpdater.app/Contents/MacOS/GoogleUpdater",
            appBundleID: "com.google.Chrome", appName: "Google Chrome", signer: "Google LLC", teamID: "EQHXZ8M8AV",
            runAtLoad: false, interval: 3600),
        Job(label: "com.google.keystone.daemon", kind: .daemon, plist: "/Library/LaunchDaemons/com.google.keystone.daemon.plist",
            program: "/Library/Google/GoogleSoftwareUpdate/GoogleSoftwareUpdate.bundle/Contents/Helpers/GoogleSoftwareUpdateDaemon",
            appBundleID: "com.google.Chrome", appName: "Google Chrome", signer: "Google LLC", teamID: "EQHXZ8M8AV",
            keepAlive: true),
        Job(label: "com.microsoft.update.agent", kind: .userAgent,
            plist: "~/Library/LaunchAgents/com.microsoft.update.agent.plist",
            program: "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app/Contents/MacOS/Microsoft Update Assistant.app",
            appBundleID: "com.microsoft.Word", appName: "Microsoft Word", signer: "Microsoft Corporation",
            teamID: "UBF8T346G9", interval: 7200),
        Job(label: "com.parallels.desktop.launch", kind: .globalAgent,
            plist: "/Library/LaunchAgents/com.parallels.desktop.launch.plist",
            program: "/Applications/Parallels Desktop.app/Contents/MacOS/prl_client_app",
            appName: "Parallels Desktop", signer: "Parallels International GmbH", teamID: "4C6364ACXT"),
        Job(label: "com.parallels.toolbox.deskctl", kind: .globalAgent,
            plist: "/Library/LaunchAgents/com.parallels.toolbox.deskctl.plist",
            program: "/Applications/Parallels Toolbox.app/Contents/MacOS/prl_deskctl_agent",
            appName: "Parallels Toolbox", isMissing: true, keepAlive: true),
        Job(label: "com.raycast.macos.launcher", kind: .userAgent,
            plist: "~/Library/LaunchAgents/com.raycast.macos.launcher.plist",
            program: "/Applications/Raycast.app/Contents/Library/LoginItems/RaycastLauncher.app",
            appName: "Raycast", signer: "Raycast Technologies Inc", teamID: "SY64MV22J9"),
        Job(label: "com.spotify.webhelper", kind: .userAgent, plist: "~/Library/LaunchAgents/com.spotify.webhelper.plist",
            program: "/Applications/Spotify.app/Contents/MacOS/SpotifyWebHelper",
            appBundleID: "com.spotify.client", appName: "Spotify", signer: "Spotify AB", teamID: "2FNC3A47ZF",
            isEnabled: false),
        Job(label: "us.zoom.ZoomDaemon", kind: .daemon, plist: "/Library/LaunchDaemons/us.zoom.ZoomDaemon.plist",
            program: "/Library/PrivilegedHelperTools/us.zoom.ZoomDaemon",
            appBundleID: "us.zoom.xos", appName: "Zoom", signer: "Zoom Video Communications, Inc.", teamID: "BJ4HAAB9B3",
            keepAlive: true),
    ] + appleJobs

    private static let appleJobs: [Job] = [
        Job(label: "com.apple.backupd-helper", kind: .daemon, plist: "/System/Library/LaunchDaemons/com.apple.backupd-helper.plist",
            program: "/System/Library/CoreServices/backupd.bundle/Contents/Resources/backupd-helper",
            isApple: true, runAtLoad: false),
        Job(label: "com.apple.cloudd", kind: .userAgent, plist: "/System/Library/LaunchAgents/com.apple.cloudd.plist",
            program: "/System/Library/PrivateFrameworks/CloudKitDaemon.framework/Support/cloudd", isApple: true, runAtLoad: false),
        Job(label: "com.apple.photoanalysisd", kind: .userAgent, plist: "/System/Library/LaunchAgents/com.apple.photoanalysisd.plist",
            program: "/System/Library/PrivateFrameworks/PhotoAnalysis.framework/Versions/A/Support/photoanalysisd",
            isApple: true, runAtLoad: false),
        Job(label: "com.apple.softwareupdated", kind: .daemon,
            plist: "/System/Library/LaunchDaemons/com.apple.softwareupdated.plist",
            program: "/System/Library/PrivateFrameworks/SoftwareUpdate.framework/Resources/softwareupdated",
            isApple: true, keepAlive: true),
        Job(label: "com.apple.Spotlight", kind: .userAgent, plist: "/System/Library/LaunchAgents/com.apple.Spotlight.plist",
            program: "/System/Library/CoreServices/Spotlight.app/Contents/MacOS/Spotlight", isApple: true, keepAlive: true),
    ]

    static func items(bundleURLs: [String: URL]) -> [StartupItem] {
        jobs.map { job in
            StartupItem(
                plistURL: url(job.plist), label: job.label, kind: job.kind, executableURL: url(job.program),
                arguments: [], appName: job.appName, appBundleURL: job.appBundleID.flatMap { bundleURLs[$0] },
                signature: signature(job), runAtLoad: job.runAtLoad, keepAlive: job.keepAlive,
                schedule: job.interval.map { .interval(seconds: $0) },
                isEnabled: job.isEnabled, isLoaded: job.isEnabled
            )
        }
    }

    /// Demo `LOGIN`: apps registered to open at login.
    static func loginItems() -> [BackgroundLoginItem] {
        [("Bitwarden", "/Applications/Bitwarden.app"), ("Notion", "/Applications/Notion.app"), ("Warp", "/Applications/Warp.app")]
            .map { BackgroundLoginItem(name: $0.0, url: URL(fileURLWithPath: $0.1, isDirectory: true)) }
    }

    private static func url(_ path: String) -> URL {
        URL(fileURLWithPath: path.hasPrefix("~") ? home + path.dropFirst() : path)
    }

    private static func signature(_ job: Job) -> StartupSignature? {
        if job.isMissing { return nil }
        if job.isApple {
            return StartupSignature(signerName: "Software Signing", teamID: nil, isApple: true, isSigned: true)
        }
        guard job.isSigned else { return .unsigned }
        let name = job.signer.map { "Developer ID Application: \($0) (\(job.teamID ?? ""))" }
        return StartupSignature(signerName: name, teamID: job.teamID, isApple: false, isSigned: true)
    }
}
