import AppUpdaterCore
import Foundation

/// One exclusion rule on the Excluded tab: an ignored app, a skipped version or a version ceiling.
struct ExcludedRule: Identifiable, Hashable {
    enum Kind: CaseIterable, Hashable {
        case ignored
        case skipped
        case ceiling
    }

    let kind: Kind
    let bundleID: String
    /// Nil when the app is no longer installed (or not scanned yet).
    let name: String?
    /// "All versions", "Skipping 6.3.1", "Staying on 20.x".
    let rule: String
    /// "6.3.2 or later will show up", "21.0.1 held back".
    var detail: String?
    var isDetailWarning = false
    /// Set by a configuration profile; the user can't remove it.
    var isManaged = false

    var id: String { "\(kind)-\(bundleID)" }
}

extension ExcludedRule.Kind {
    var title: String {
        switch self {
        case .ignored: String(localized: "Ignored apps")
        case .skipped: String(localized: "Skipped versions")
        case .ceiling: String(localized: "Version ceilings")
        }
    }

    var hint: String {
        switch self {
        case .ignored: String(localized: "Never checked or updated")
        case .skipped: String(localized: "Newer releases show up again")
        case .ceiling: String(localized: "Newer major versions are held back")
        }
    }

    var symbol: String {
        switch self {
        case .ignored: "eye.slash"
        case .skipped: "forward.end"
        case .ceiling: "arrow.up.to.line"
        }
    }

    var actionTitle: String {
        switch self {
        case .ignored, .skipped: String(localized: "Include Again")
        case .ceiling: String(localized: "Remove Ceiling")
        }
    }
}

/// Builds the Excluded tab's rules from the view model's exclusions.
@MainActor
enum ExcludedRuleBuilder {
    static func rules(viewModel: UpdatesViewModel) -> [ExcludedRule] {
        let apps = Dictionary(viewModel.installedApps.map { ($0.bundleIdentifier, $0) }) { first, _ in first }
        let exclusions = viewModel.exclusions
        let ignored = exclusions.ignoredBundleIdentifiers.map { id in
            ExcludedRule(
                kind: .ignored, bundleID: id, name: apps[id]?.name, rule: String(localized: "All versions"),
                isManaged: viewModel.isIgnoreLocked(id)
            )
        }
        let skipped = exclusions.skippedVersions.map { id, version in
            ExcludedRule(
                kind: .skipped, bundleID: id, name: apps[id]?.name,
                rule: String(localized: "Skipping \(version)"),
                detail: nextVersion(after: version).map { String(localized: "\($0) or later will show up") }
            )
        }
        let ceilings = viewModel.versionCeilings.map { entry in
            ExcludedRule(
                kind: .ceiling, bundleID: entry.bundleID, name: apps[entry.bundleID]?.name,
                rule: String(localized: "Staying on \(entry.ceiling).x"),
                detail: heldBack(viewModel.checkResults[entry.bundleID]?.latestVersion, ceiling: entry.ceiling)
                    .map { String(localized: "\($0) held back") },
                isDetailWarning: true
            )
        }
        return sorted(ignored) + sorted(skipped) + sorted(ceilings)
    }

    /// Installed apps by name, then rules for apps no longer installed by bundle id.
    static func sorted(_ rules: [ExcludedRule]) -> [ExcludedRule] {
        rules.sorted { lhs, rhs in
            switch (lhs.name, rhs.name) {
            case let (left?, right?): left.localizedStandardCompare(right) == .orderedAscending
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): lhs.bundleID < rhs.bundleID
            }
        }
    }

    /// "6.3.1" → "6.3.2": the smallest release that is offered again.
    static func nextVersion(after version: String) -> String? {
        var parts = version.split(separator: ".").map(String.init)
        guard let last = parts.last, let number = Int(last) else { return nil }
        parts[parts.count - 1] = String(number + 1)
        return parts.joined(separator: ".")
    }

    /// The newest known version when it lies beyond the ceiling.
    static func heldBack(_ latest: String?, ceiling: String) -> String? {
        guard let latest, latest != ceiling, !latest.hasPrefix(ceiling + ".") else { return nil }
        return latest
    }
}
