import Foundation
import MaintenanceCore

/// Plain-language guidance for one finding: what it is, why it matters, what to do and where.
struct SecurityGuidance: Hashable {
    /// One non-technical sentence describing the protection.
    let summary: String
    /// What could happen while the protection is weak.
    let risk: String
    /// Concrete steps to fix it.
    let fix: String
    /// Title of the main action button; nil when there is no pane to open.
    let actionTitle: String?
    /// System Settings pane the action opens.
    let settingsURL: URL?
    /// Apple Support article.
    let learnMoreURL: URL?
}

/// System Settings deep links (macOS 13+ extension identifiers, verified against the
/// installed `*.appex` bundles on macOS 14–26) and Apple Support articles.
enum SecurityLinks {
    private static let scheme = "x-apple.systempreferences:"

    static let fileVault = settings("com.apple.settings.PrivacySecurity.extension?FileVault")
    /// The firewall moved to Network settings in macOS 13; the anchor selects its row.
    static let firewall = settings("com.apple.Network-Settings.extension?Firewall")
    static let gatekeeper = settings("com.apple.settings.PrivacySecurity.extension?Security")
    static let softwareUpdate = settings("com.apple.Software-Update-Settings.extension")
    static let lockScreen = settings("com.apple.Lock-Screen-Settings.extension")
    static let remoteLogin = settings("com.apple.Sharing-Settings.extension?Services_RemoteLogin")

    static func settings(_ path: String) -> URL? { URL(string: scheme + path) }

    static let fileVaultHelp = URL(string: "https://support.apple.com/guide/mac-help/protect-data-on-your-mac-with-filevault-mh11785/mac")
    static let firewallHelp = URL(string: "https://support.apple.com/guide/mac-help/block-connections-to-your-mac-with-a-firewall-mh34041/mac")
    static let sipHelp = URL(string: "https://support.apple.com/en-us/102149")
    static let gatekeeperHelp = URL(string: "https://support.apple.com/en-us/102445")
    static let updatesHelp = URL(string: "https://support.apple.com/en-us/108382")
    static let screenLockHelp = URL(string: "https://support.apple.com/guide/mac-help/require-a-password-after-waking-your-mac-mchlp2270/mac")
    static let remoteLoginHelp = URL(string: "https://support.apple.com/guide/mac-help/allow-a-remote-computer-to-access-your-mac-mchlp1066/mac")
    static let malwareHelp = URL(string: "https://support.apple.com/guide/security/protecting-against-malware-sec469d47bd8/web")
}

extension SecurityCheckKind {
    var guidance: SecurityGuidance {
        switch self {
        case .fileVault: Self.fileVaultGuidance
        case .firewall: Self.firewallGuidance
        case .firewallStealth: Self.stealthGuidance
        case .systemIntegrityProtection: Self.sipGuidance
        case .gatekeeper: Self.gatekeeperGuidance
        case .automaticUpdates: Self.updatesGuidance
        case .screenLock: Self.screenLockGuidance
        case .remoteLogin: Self.remoteLoginGuidance
        case .xprotect: Self.xprotectGuidance
        }
    }

    private static var fileVaultGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Encrypts everything on your disk so only someone with your password can read it."),
            risk: String(localized: "If your Mac is lost or stolen, anyone could read your files, photos and saved passwords straight off the disk."),
            fix: String(localized: "Open FileVault settings and click Turn On. Store the recovery key somewhere safe. Encryption runs in the background while you keep working."),
            actionTitle: String(localized: "Open FileVault Settings"),
            settingsURL: SecurityLinks.fileVault,
            learnMoreURL: SecurityLinks.fileVaultHelp
        )
    }

    private static var firewallGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Stops other devices on the network from connecting to apps on your Mac."),
            risk: String(localized: "On public Wi-Fi (cafés, airports, hotels) strangers' devices can reach services running on your Mac."),
            fix: String(localized: "Open Network settings, choose Firewall and switch it on. Your apps keep working; macOS asks before a new app may accept connections."),
            actionTitle: String(localized: "Open Firewall Settings"),
            settingsURL: SecurityLinks.firewall,
            learnMoreURL: SecurityLinks.firewallHelp
        )
    }

    private static var stealthGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Keeps your Mac silent when strangers on the network probe it, for example with ping."),
            risk: String(localized: "Scanners on shared networks can find your Mac and look for weak spots. Low risk at home, more useful on public Wi-Fi."),
            fix: String(localized: "Open Firewall settings, click Options… and turn on “Enable stealth mode”. The firewall itself has to be on."),
            actionTitle: String(localized: "Open Firewall Settings"),
            settingsURL: SecurityLinks.firewall,
            learnMoreURL: SecurityLinks.firewallHelp
        )
    }

    private static var sipGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Locks the core macOS files so no app, not even one with your admin password, can change them."),
            risk: String(localized: "Malware that gets admin rights could modify macOS itself and hide from security tools."),
            fix: String(localized: "It can only be turned back on from macOS Recovery: start up in Recovery, open Terminal, run “csrutil enable” and restart. If you turned it off on purpose for development, you can leave it."),
            actionTitle: nil,
            settingsURL: nil,
            learnMoreURL: SecurityLinks.sipHelp
        )
    }

    private static var gatekeeperGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Checks every app you open and blocks ones from unknown or untrusted developers."),
            risk: String(localized: "Any downloaded app, including malware disguised as a useful tool, opens without a warning."),
            fix: String(localized: "Open Privacy & Security settings and, under Security, set “Allow applications from” to App Store & Known Developers."),
            actionTitle: String(localized: "Open Security Settings"),
            settingsURL: SecurityLinks.gatekeeper,
            learnMoreURL: SecurityLinks.gatekeeperHelp
        )
    }

    private static var updatesGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Lets macOS download and install security fixes on its own."),
            risk: String(localized: "Fixes for security holes that attackers already use only reach your Mac when you remember to update by hand."),
            fix: String(localized: "Open Software Update, click ⓘ next to Automatic Updates and turn on “Install Security Responses and system files”."),
            actionTitle: String(localized: "Open Software Update"),
            settingsURL: SecurityLinks.softwareUpdate,
            learnMoreURL: SecurityLinks.updatesHelp
        )
    }

    private static var screenLockGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Asks for your password when your Mac wakes from sleep or the screen saver."),
            risk: String(localized: "Anyone passing an unattended Mac gets full access to your email, accounts and files."),
            fix: String(localized: "Open Lock Screen settings and set “Require password after screen saver begins or display is turned off” to Immediately or a few minutes."),
            actionTitle: String(localized: "Open Lock Screen Settings"),
            settingsURL: SecurityLinks.lockScreen,
            learnMoreURL: SecurityLinks.screenLockHelp
        )
    }

    private static var remoteLoginGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Remote Login (SSH) lets other computers sign in to your Mac over the network."),
            risk: String(localized: "While it is on, anyone on your network can try to guess your password and get a command line on your Mac."),
            fix: String(localized: "If you don't use SSH, open Sharing settings and switch Remote Login off. If you rely on it, you can hide this recommendation."),
            actionTitle: String(localized: "Open Sharing Settings"),
            settingsURL: SecurityLinks.remoteLogin,
            learnMoreURL: SecurityLinks.remoteLoginHelp
        )
    }

    private static var xprotectGuidance: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "XProtect is the malware scanner built into macOS. Apple refreshes its list of known threats in the background."),
            risk: String(localized: "With an outdated list, newer known malware isn't recognized or removed."),
            fix: String(localized: "Open Software Update, make sure “Install Security Responses and system files” is on, then check for updates. The list usually refreshes within a day."),
            actionTitle: String(localized: "Open Software Update"),
            settingsURL: SecurityLinks.softwareUpdate,
            learnMoreURL: SecurityLinks.malwareHelp
        )
    }
}

/// Guidance for the leftover privacy permissions finding.
enum PermissionGuidance {
    static var leftover: SecurityGuidance {
        SecurityGuidance(
            summary: String(localized: "Some apps still hold access to things like your camera, files or keystrokes, but are uninstalled or haven't been opened in 90 days."),
            risk: String(localized: "Access left behind can be reused if the app, or something posing as it, comes back. The fewer apps with access, the less can go wrong."),
            fix: String(localized: "Open the matching Privacy & Security list for each app below and switch its access off, or select it and click –."),
            actionTitle: nil,
            settingsURL: nil,
            learnMoreURL: nil
        )
    }
}
