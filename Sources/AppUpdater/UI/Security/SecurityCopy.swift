import Foundation
import MaintenanceCore
import SwiftUI

/// Copy and glyphs of the Security page that follow the demo (docs/ideas/ui-redesign/pages/security.html).
extension SecurityCheckKind {
    /// Demo order: network first, then the lock-screen and disk, then system protections.
    static let displayOrder: [SecurityCheckKind] = [
        .firewall, .remoteLogin, .firewallStealth, .screenLock, .fileVault,
        .systemIntegrityProtection, .gatekeeper, .automaticUpdates, .xprotect,
    ]

    /// Monochrome outline glyph.
    var glyph: String {
        switch self {
        case .firewall: "rectangle.split.3x3"
        case .remoteLogin: "apple.terminal"
        case .firewallStealth: "eye.slash"
        case .screenLock: "lock.display"
        case .fileVault: "lock"
        case .systemIntegrityProtection: "cpu"
        case .gatekeeper: "checkmark.shield"
        case .automaticUpdates: "arrow.clockwise"
        case .xprotect: "ladybug"
        }
    }

    /// Where the setting lives in System Settings.
    var place: String {
        switch self {
        case .firewall: String(localized: "Network › Firewall")
        case .remoteLogin: String(localized: "General › Sharing")
        case .firewallStealth: String(localized: "Network › Firewall › Options")
        case .screenLock: String(localized: "Lock Screen")
        case .fileVault: String(localized: "Privacy & Security › FileVault")
        case .systemIntegrityProtection: String(localized: "macOS Recovery")
        case .gatekeeper: String(localized: "Privacy & Security › Security")
        case .automaticUpdates, .xprotect: String(localized: "General › Software Update")
        }
    }

    /// Word for the secure state: Remote Login is safe when it is off.
    var secureWord: String {
        self == .remoteLogin ? String(localized: "Off") : String(localized: "On")
    }

    /// Word for the insecure state.
    var insecureWord: String {
        self == .remoteLogin ? String(localized: "On") : String(localized: "Off")
    }

    /// Numbered steps; `**bold**` marks the names of settings.
    var steps: [String] {
        switch self {
        case .firewall: [
            String(localized: "Open **Network** settings and choose **Firewall**."),
            String(localized: "Switch the firewall on."),
            String(localized: "Your apps keep working; macOS asks before a new app may accept connections."),
        ]
        case .remoteLogin: [
            String(localized: "Open **Sharing** settings."),
            String(localized: "Switch **Remote Login** off if you don't use SSH."),
            String(localized: "If you rely on it, hide this recommendation."),
        ]
        case .firewallStealth: [
            String(localized: "Open **Firewall** settings and click **Options…**"),
            String(localized: "Turn on **Enable stealth mode**. The firewall itself has to be on."),
        ]
        case .screenLock: [
            String(localized: "Open **Lock Screen** settings."),
            String(localized: "Set **Require password after screen saver begins or display is turned off** to Immediately or a few minutes."),
        ]
        case .fileVault: [
            String(localized: "Open FileVault settings and click **Turn On**."),
            String(localized: "Store the recovery key somewhere safe."),
            String(localized: "Encryption runs in the background while you keep working."),
        ]
        case .systemIntegrityProtection: [
            String(localized: "Start up in macOS Recovery and open Terminal."),
            String(localized: "Run **csrutil enable** and restart."),
            String(localized: "If you turned it off on purpose for development, you can leave it."),
        ]
        case .gatekeeper: [
            String(localized: "Open **Privacy & Security** settings."),
            String(localized: "Under Security, set **Allow applications from** to App Store & Known Developers."),
        ]
        case .automaticUpdates: [
            String(localized: "Open **Software Update** and click ⓘ next to Automatic Updates."),
            String(localized: "Turn on **Install Security Responses and system files**."),
        ]
        case .xprotect: [
            String(localized: "Open **Software Update**."),
            String(localized: "Make sure **Install Security Responses and system files** is on, then check for updates."),
        ]
        }
    }
}

extension SecuritySeverity {
    var title: String {
        switch self {
        case .low: String(localized: "Low")
        case .medium: String(localized: "Medium")
        case .high: String(localized: "High")
        case .critical: String(localized: "Critical")
        }
    }
}

extension PrivacyService {
    /// Monochrome outline glyph for the permission group header and inspector lists.
    var glyph: String {
        switch self {
        case .camera: "video"
        case .microphone: "mic"
        case .screenCapture: "rectangle.dashed.badge.record"
        case .accessibility: "accessibility"
        case .fullDiskAccess: "internaldrive"
        case .inputMonitoring: "keyboard"
        case .contacts: "person"
        case .calendar: "calendar"
        case .photos: "photo"
        case .automation: "gearshape.2"
        }
    }

    /// Demo order of the permission groups.
    static let displayOrder: [PrivacyService] = [
        .fullDiskAccess, .accessibility, .screenCapture, .camera, .microphone,
        .inputMonitoring, .automation, .contacts, .calendar, .photos,
    ]
}

extension SecurityFinding {
    /// Outline glyph shown in rows and the inspector.
    var glyph: String {
        switch source {
        case .check(let result): result.kind.glyph
        case .leftoverPermissions: "hand.raised"
        }
    }

    var checkKind: SecurityCheckKind? {
        if case .check(let result) = source { return result.kind }
        return nil
    }
}

/// Parses the `**bold**` markers of a step: setting names are medium weight in the primary label colour.
enum SecurityMarkdown {
    static func attributed(_ string: String, size: CGFloat) -> AttributedString {
        var text = (try? AttributedString(markdown: string)) ?? AttributedString(string)
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].inlinePresentationIntent = nil
            text[run.range].font = .system(size: size, weight: .medium)
            text[run.range].foregroundColor = Theme.Palette.textPrimary
        }
        return text
    }
}
