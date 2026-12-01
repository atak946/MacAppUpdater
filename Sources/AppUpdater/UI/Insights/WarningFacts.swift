import AppUpdaterCore
import Foundation

/// One labelled fact in the warning inspector (`.kv` row): "Required macOS  15.2".
struct WarningFact: Identifiable, Hashable {
    enum Style: Hashable {
        case plain
        /// `dd.mono`: identifiers, hosts, Gatekeeper output.
        case mono
        /// `dd.mono.changed`: the value that changed, in red.
        case changed
        /// `dt.full` + `dd.mono.full`: label above a full-width monospaced value (paths).
        case block
    }

    var id: String { label }
    let label: String
    let value: String
    var style: Style = .plain
}

/// The concrete facts known about a warning: what triggered it, then the app's own details.
enum WarningFacts {
    static func facts(for entry: AppWarningEntry, insight: AppInsight?) -> [WarningFact] {
        kindFacts(entry.warning.kind) + appFacts(entry.app, insight: insight)
    }

    private static func kindFacts(_ kind: AppWarning.Kind) -> [WarningFact] {
        switch kind {
        case .intelOnly:
            [WarningFact(label: String(localized: "Architecture"), value: String(localized: "Intel (x86_64) only"))]
        case .updateRequiresNewerMacOS(let required), .appRequiresNewerMacOS(let required):
            [
                WarningFact(label: String(localized: "Required macOS"), value: required),
                WarningFact(label: String(localized: "This Mac runs"), value: currentMacOS),
            ]
        case .unsigned:
            [WarningFact(label: String(localized: "Signature"), value: String(localized: "None or ad-hoc"))]
        case .signatureInvalid(let reason):
            [WarningFact(label: String(localized: "Validation error"), value: reason, style: .mono)]
        case .teamIdentifierChanged(let old, let new):
            [
                WarningFact(label: String(localized: "Previous team"), value: old, style: .mono),
                WarningFact(label: String(localized: "Current team"), value: new, style: .changed),
            ]
        case .notOpenedInLongTime(let days):
            [WarningFact(label: String(localized: "Not opened for"), value: String(localized: "\(days) days"))]
        case .notNotarized(let reason, _):
            [WarningFact(label: String(localized: "Gatekeeper says"), value: reason, style: .mono)]
        case .downloadHostChanged(let previous, let current):
            [
                WarningFact(label: String(localized: "Previous host"), value: previous, style: .mono),
                WarningFact(label: String(localized: "New host"), value: current, style: .mono),
            ]
        case .managedByVendor(let updaterName):
            [WarningFact(label: String(localized: "Updated by"), value: updaterName)]
        }
    }

    private static func appFacts(_ app: InstalledApp, insight: AppInsight?) -> [WarningFact] {
        var facts = [WarningFact(label: String(localized: "Installed version"), value: version(of: app))]
        if let size = insight?.sizeInBytes {
            facts.append(WarningFact(label: String(localized: "Size"), value: InsightsStyle.bytes(size)))
        }
        if let lastUsed = insight?.lastUsedDate {
            facts.append(WarningFact(label: String(localized: "Last opened"), value: InsightsFormat.shortDay(lastUsed)))
        }
        facts.append(WarningFact(label: String(localized: "Installed from"), value: source(of: app)))
        facts.append(WarningFact(label: String(localized: "Bundle ID"), value: app.bundleIdentifier, style: .mono))
        facts.append(WarningFact(label: String(localized: "Location"), value: app.url.path, style: .block))
        return facts
    }

    /// "App Store" or "Direct download".
    static func source(of app: InstalledApp) -> String {
        app.isFromAppStore ? String(localized: "App Store") : String(localized: "Direct download")
    }

    private static func version(of app: InstalledApp) -> String {
        guard let build = app.buildVersion, !build.isEmpty, build != app.shortVersion else { return app.shortVersion }
        return "\(app.shortVersion) (\(build))"
    }

    private static var currentMacOS: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }
}
