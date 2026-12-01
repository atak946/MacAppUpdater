import Foundation
import MaintenanceCore
import SwiftUI

// MARK: - Tier

extension SecurityTier {
    var title: String {
        switch self {
        case .needsAction: String(localized: "Needs action")
        case .recommended: String(localized: "Recommended")
        case .unknown: String(localized: "Couldn't check")
        case .ok: String(localized: "OK")
        }
    }

    var tint: Color {
        switch self {
        case .needsAction: Theme.Palette.danger
        case .recommended: Theme.Palette.warning
        case .unknown: Theme.Palette.textTertiary
        case .ok: Theme.Palette.success
        }
    }

    var symbol: String {
        switch self {
        case .needsAction: "exclamationmark"
        case .recommended: "lightbulb.fill"
        case .unknown: "questionmark"
        case .ok: "checkmark"
        }
    }
}

// MARK: - Finding presentation

extension SecurityFinding {
    var title: String {
        switch source {
        case .check(let result): result.kind.title
        case .leftoverPermissions: String(localized: "Leftover app permissions")
        }
    }

    var symbol: String {
        switch source {
        case .check(let result): result.kind.symbol
        case .leftoverPermissions: "hand.raised.fill"
        }
    }

    var iconTint: Color {
        switch source {
        case .check(let result): result.kind.tint
        case .leftoverPermissions: Theme.Palette.brandSecondary
        }
    }

    /// What App Updater found, in concrete terms.
    var facts: String {
        switch source {
        case .check(let result): result.facts
        case .leftoverPermissions(let entries):
            String(localized: "\(entries.count) permissions held by removed or unused apps")
        }
    }
}

// MARK: - Check facts

extension SecurityCheckResult {
    /// The current state as a short sentence, with concrete numbers where available.
    var facts: String {
        guard status != .unknown else {
            return String(localized: "macOS didn't let App Updater read this setting. Open Settings to check it yourself.")
        }
        let isOn = status == .on
        switch kind {
        case .fileVault:
            return isOn ? String(localized: "Your disk is encrypted.") : String(localized: "Your disk is not encrypted.")
        case .firewall:
            return isOn ? String(localized: "The firewall is on.") : String(localized: "The firewall is off.")
        case .firewallStealth:
            return isOn ? String(localized: "Stealth mode is on.") : String(localized: "Stealth mode is off.")
        case .systemIntegrityProtection:
            return isOn ? String(localized: "System Integrity Protection is enabled.") : String(localized: "System Integrity Protection is disabled.")
        case .gatekeeper:
            return isOn
                ? String(localized: "Only apps from the App Store and identified developers open freely.")
                : String(localized: "Apps from anywhere open without a check.")
        case .automaticUpdates:
            return automaticUpdatesFacts(isOn: isOn)
        case .screenLock:
            return screenLockFacts(isOn: isOn)
        case .remoteLogin:
            return isOn ? String(localized: "Remote Login (SSH) is on.") : String(localized: "Remote Login (SSH) is off.")
        case .xprotect:
            return xprotectFacts
        }
    }

    private func automaticUpdatesFacts(isOn: Bool) -> String {
        guard isOn else { return String(localized: "macOS doesn't check for or download updates on its own.") }
        switch detail {
        case "installsMacOS": return String(localized: "Updates are checked, downloaded and installed automatically.")
        case "downloadsOnly": return String(localized: "Updates download automatically; macOS upgrades wait for you to install them.")
        default: return String(localized: "Updates are checked and downloaded automatically.")
        }
    }

    private func screenLockFacts(isOn: Bool) -> String {
        guard isOn else { return String(localized: "No password is asked after sleep or the screen saver.") }
        guard let seconds = detail.flatMap(Int.init) else { return String(localized: "A password is required after sleep.") }
        if seconds == 0 { return String(localized: "A password is required immediately after sleep.") }
        let delay = Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        return String(localized: "A password is required \(delay) after sleep.")
    }

    private var xprotectFacts: String {
        guard let date else { return String(localized: "The malware list couldn't be found.") }
        let updated = date.formatted(.relative(presentation: .named))
        guard let version = detail else { return String(localized: "Malware list updated \(updated).") }
        return String(localized: "Malware list version \(version), updated \(updated).")
    }
}

// MARK: - Permission flags

extension PermissionFlag {
    /// Why the permission was flagged, for the leftover permissions card.
    var reason: String {
        switch self {
        case .notInstalled: String(localized: "App is no longer installed")
        case .unused: String(localized: "Not opened in over 90 days")
        }
    }
}
