import AppUpdaterCore
import Foundation

/// Plain-language explanation of one warning category: what it is, why it matters and
/// what to do. Shown as the group header and in each row's expanded detail.
struct WarningCategoryCopy {
    /// Plural group title ("Intel-only apps").
    let title: String
    /// One line under the group title.
    let summary: String
    let meaning: String
    let impact: String
    let remedy: String
    let symbol: String
}

extension WarningCategory {
    var copy: WarningCategoryCopy {
        switch self {
        case .intelOnly, .updateRequiresNewerMacOS, .appRequiresNewerMacOS: compatibilityCopy
        case .unsigned, .signatureInvalid, .teamIdentifierChanged: signatureCopy
        case .updateNotNotarized, .appNotNotarized, .downloadHostChanged: gatekeeperCopy
        case .notOpenedInLongTime, .managedByVendor: housekeepingCopy
        }
    }

    private var compatibilityCopy: WarningCategoryCopy {
        switch self {
        case .updateRequiresNewerMacOS:
            WarningCategoryCopy(
                title: String(localized: "Updates that need a newer macOS"),
                summary: String(localized: "The available update will not open on the macOS this Mac runs."),
                meaning: String(localized: "The latest release declares a minimum macOS version higher than the one running on this Mac."),
                impact: String(localized: "If you install it, the app will refuse to open until you upgrade macOS. The version you have now keeps working."),
                remedy: String(localized: "Skip this update and stay on the current version, or upgrade macOS first. Dismiss this once you have decided."),
                symbol: "macwindow.badge.plus"
            )
        case .appRequiresNewerMacOS:
            WarningCategoryCopy(
                title: String(localized: "Apps that need a newer macOS"),
                summary: String(localized: "The installed copy declares a newer minimum macOS than this Mac runs."),
                meaning: String(localized: "The app on disk says it needs a newer macOS, usually because it was copied from another Mac or installed by a tool that skipped the check."),
                impact: String(localized: "It may not launch at all, or crash when it reaches features this macOS does not have."),
                remedy: String(localized: "Upgrade macOS, or download an older release that supports your macOS from the developer."),
                symbol: "macwindow.badge.plus"
            )
        default:
            WarningCategoryCopy(
                title: String(localized: "Intel-only apps"),
                summary: String(localized: "Built only for Intel processors and translated by Rosetta 2."),
                meaning: String(localized: "The app contains only Intel (x86_64) code. On Apple Silicon, macOS translates it on the fly with Rosetta 2."),
                impact: String(localized: "It starts slower and uses more battery and memory than a native app. Apple has said Rosetta 2 will be fully available only through macOS 27, so the app may stop launching on a later macOS."),
                remedy: String(localized: "Look for an Apple Silicon or Universal build on the developer's site. If there is none and you rarely use the app, consider a native alternative."),
                symbol: "cpu"
            )
        }
    }

    private var signatureCopy: WarningCategoryCopy {
        switch self {
        case .signatureInvalid:
            WarningCategoryCopy(
                title: String(localized: "Broken signatures"),
                summary: String(localized: "The app's files no longer match its code signature."),
                meaning: String(localized: "The app is signed, but files inside the bundle were changed after signing."),
                impact: String(localized: "Causes include a failed update, disk damage, a plugin that patches the app, or tampering. macOS may refuse to launch it, and keychain or privacy permissions can stop working."),
                remedy: String(localized: "Delete the app and reinstall it from the developer's site or the App Store. If you patched it on purpose, dismiss this."),
                symbol: "xmark.seal.fill"
            )
        case .teamIdentifierChanged:
            WarningCategoryCopy(
                title: String(localized: "Developer changed"),
                summary: String(localized: "Now signed by a different Apple developer team than before."),
                meaning: String(localized: "The app is signed by a different developer team than the last time App Updater checked it."),
                impact: String(localized: "This happens legitimately when an app is sold or a company reorganizes, but it is also what a replaced, malicious copy looks like."),
                remedy: String(localized: "Look for an announcement on the developer's site or in the release notes. If the change is legitimate, dismiss this; it comes back if the team changes again."),
                symbol: "person.badge.shield.exclamationmark"
            )
        default:
            WarningCategoryCopy(
                title: String(localized: "Unsigned apps"),
                summary: String(localized: "No developer signature, so macOS cannot tell who built them."),
                meaning: String(localized: "The app has no Developer ID signature (or only an ad-hoc one), so its origin and integrity cannot be verified."),
                impact: String(localized: "Common for open-source and self-built tools, but malware is often unsigned too. Gatekeeper warns on first launch and updates cannot be checked against the original developer."),
                remedy: String(localized: "If you built it yourself or trust its source, dismiss this. Otherwise download the official signed release."),
                symbol: "seal"
            )
        }
    }

    private var gatekeeperCopy: WarningCategoryCopy {
        switch self {
        case .updateNotNotarized:
            WarningCategoryCopy(
                title: String(localized: "Updates rejected by Gatekeeper"),
                summary: String(localized: "A downloaded update failed Apple's notarization check."),
                meaning: String(localized: "Gatekeeper rejected the update App Updater downloaded: it is not notarized by Apple or fails Apple's checks."),
                impact: String(localized: "Apple scans notarized software for known malware. A rejected update may be a build the developer forgot to notarize, or a tampered download."),
                remedy: String(localized: "Do not install it unless you trust the source. Check the developer's site for a notarized build or wait for the next release."),
                symbol: "checkmark.shield"
            )
        case .appNotNotarized:
            WarningCategoryCopy(
                title: String(localized: "Apps not notarized"),
                summary: String(localized: "Not checked by Apple's malware scan; common for older apps."),
                meaning: String(localized: "Gatekeeper does not accept the installed app because Apple has not notarized it."),
                impact: String(localized: "Typical for older, open-source and hobby apps. If you have opened it before it keeps working; it simply was not scanned by Apple."),
                remedy: String(localized: "If you trust the developer, dismiss this. Prefer a notarized release when one exists."),
                symbol: "checkmark.shield"
            )
        default:
            WarningCategoryCopy(
                title: String(localized: "Download server changed"),
                summary: String(localized: "Updates now come from a different server than before."),
                meaning: String(localized: "This update downloads from a different host than earlier updates of the same app."),
                impact: String(localized: "Usually the developer moved to a new CDN or domain. Rarely, it means the update feed was redirected to a malicious server."),
                remedy: String(localized: "If the new host belongs to the developer, dismiss this. If it looks unfamiliar, verify the release on the developer's site before installing."),
                symbol: "network.badge.shield.half.filled"
            )
        }
    }

    private var housekeepingCopy: WarningCategoryCopy {
        switch self {
        case .managedByVendor:
            WarningCategoryCopy(
                title: String(localized: "Updated by another tool"),
                summary: String(localized: "A vendor updater owns these apps; nothing is wrong."),
                meaning: String(localized: "The vendor's own updater (such as Microsoft AutoUpdate, Setapp or Creative Cloud) installs updates for this app."),
                impact: String(localized: "Updating it from here could conflict with that tool or break licensing, so App Updater leaves it alone."),
                remedy: String(localized: "Use the vendor's tool to update. This is only a notice: dismiss it or hide all notices of this kind."),
                symbol: "arrow.triangle.2.circlepath.circle"
            )
        default:
            WarningCategoryCopy(
                title: String(localized: "Not opened recently"),
                summary: String(localized: "Apps you have not launched in a long time."),
                meaning: String(localized: "macOS has no record of this app being opened for a long time."),
                impact: String(localized: "Unused apps take disk space, may keep background helpers or login items running, and still need security updates."),
                remedy: String(localized: "Uninstall it if you no longer need it. If you use it rarely on purpose, dismiss this or hide all notices of this kind."),
                symbol: "moon.zzz"
            )
        }
    }
}
