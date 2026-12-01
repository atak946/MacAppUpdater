import Foundation
import MaintenanceCore

/// Security page demo data, mirroring docs/ideas/ui-redesign/pages/security.html ("Issues" state):
/// the firewall off, Remote Login on, stealth mode off but hidden, screen lock unreadable, the rest on;
/// permissions grouped like the demo, with demo apps standing in for apps the fixtures don't have.
enum DemoSecurityFixtures {
    private static let day: TimeInterval = 86_400

    static let hiddenFindings: Set<String> = ["check." + SecurityCheckKind.firewallStealth.rawValue]

    static func report(now: Date) -> SecurityReport {
        SecurityReport(results: [
            SecurityCheckResult(kind: .fileVault, status: .on),
            SecurityCheckResult(kind: .firewall, status: .off),
            SecurityCheckResult(kind: .firewallStealth, status: .off),
            SecurityCheckResult(kind: .systemIntegrityProtection, status: .on),
            SecurityCheckResult(kind: .gatekeeper, status: .on),
            SecurityCheckResult(kind: .automaticUpdates, status: .on, detail: "installsMacOS"),
            SecurityCheckResult(kind: .screenLock, status: .unknown),
            SecurityCheckResult(kind: .remoteLogin, status: .on),
            SecurityCheckResult(kind: .xprotect, status: .on, detail: "5297", date: now.addingTimeInterval(-day)),
        ], checkedAt: now.addingTimeInterval(-120))
    }

    private struct Grant {
        let service: PrivacyService
        let bundleID: String
        let name: String
        let daysAgo: Double?
        var isAllowed = true
        var isGone = false
    }

    private static let grants: [Grant] = [
        Grant(service: .fullDiskAccess, bundleID: "com.googlecode.iterm2", name: "iTerm2", daysAgo: 0),
        Grant(service: .fullDiskAccess, bundleID: "com.microsoft.VSCode", name: "Visual Studio Code", daysAgo: 0),
        Grant(service: .fullDiskAccess, bundleID: "com.docker.docker", name: "Docker", daysAgo: 3),
        Grant(service: .fullDiskAccess, bundleID: "com.figma.Desktop", name: "Figma", daysAgo: 150),
        Grant(service: .accessibility, bundleID: "com.knollsoft.Rectangle", name: "Rectangle", daysAgo: 0),
        Grant(service: .accessibility, bundleID: "md.obsidian", name: "Obsidian", daysAgo: 1),
        Grant(service: .accessibility, bundleID: "us.zoom.xos", name: "Zoom", daysAgo: 2),
        Grant(service: .accessibility, bundleID: "org.blenderfoundation.blender", name: "Blender", daysAgo: 120),
        Grant(service: .screenCapture, bundleID: "us.zoom.xos", name: "Zoom", daysAgo: 2),
        Grant(service: .screenCapture, bundleID: "com.google.Chrome", name: "Google Chrome", daysAgo: 0),
        Grant(service: .screenCapture, bundleID: "com.knollsoft.Rectangle", name: "Rectangle", daysAgo: 0),
        Grant(service: .camera, bundleID: "us.zoom.xos", name: "Zoom", daysAgo: 2),
        Grant(service: .camera, bundleID: "com.google.Chrome", name: "Google Chrome", daysAgo: 0),
        Grant(service: .camera, bundleID: "com.skype.skype", name: "Skype", daysAgo: nil, isGone: true),
        Grant(service: .microphone, bundleID: "us.zoom.xos", name: "Zoom", daysAgo: 2),
        Grant(service: .microphone, bundleID: "com.google.Chrome", name: "Google Chrome", daysAgo: 0),
        Grant(service: .microphone, bundleID: "com.skype.skype", name: "Skype", daysAgo: nil, isGone: true),
        Grant(service: .microphone, bundleID: "com.spotify.client", name: "Spotify", daysAgo: 0, isAllowed: false),
        Grant(service: .inputMonitoring, bundleID: "com.knollsoft.Rectangle", name: "Rectangle", daysAgo: 0),
        Grant(service: .inputMonitoring, bundleID: "com.googlecode.iterm2", name: "iTerm2", daysAgo: 0),
        Grant(service: .automation, bundleID: "com.knollsoft.Rectangle", name: "Rectangle", daysAgo: 0),
        Grant(service: .automation, bundleID: "com.googlecode.iterm2", name: "iTerm2", daysAgo: 0),
        Grant(service: .contacts, bundleID: "com.apple.iWork.Keynote", name: "Keynote", daysAgo: 1, isAllowed: false),
    ]

    static func permissions(bundleURLs: [String: URL], now: Date) -> [PermissionEntry] {
        grants.map { grant in
            let lastUsed = grant.daysAgo.map { now.addingTimeInterval(-$0 * day - 3600) }
            var flags: Set<PermissionFlag> = []
            if grant.isGone { flags.insert(.notInstalled) }
            if let days = grant.daysAgo, days > 90 { flags.insert(.unused) }
            return PermissionEntry(
                service: grant.service, client: grant.bundleID, isPath: false, isAllowed: grant.isAllowed,
                lastModified: lastUsed, appName: grant.name,
                appURL: grant.isGone ? nil : bundleURLs[grant.bundleID],
                lastUsed: lastUsed, flags: flags
            )
        }
    }
}
