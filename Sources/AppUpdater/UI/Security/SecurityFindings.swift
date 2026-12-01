import Foundation
import MaintenanceCore

/// How urgent a finding is, in display order.
enum SecurityTier: Int, Comparable, CaseIterable {
    /// An important protection is off.
    case needsAction
    /// A lesser protection is off; optional, can be hidden.
    case recommended
    /// The setting couldn't be read.
    case unknown
    /// Protection is on.
    case ok

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One item on the Security screen: a system check or the leftover permissions summary.
struct SecurityFinding: Identifiable, Hashable {
    enum Source: Hashable {
        case check(SecurityCheckResult)
        /// Granted permissions held by removed or long-unused apps.
        case leftoverPermissions([PermissionEntry])
    }

    let id: String
    let tier: SecurityTier
    let source: Source

    /// Only optional recommendations can be hidden; urgent ones always stay visible.
    var isDismissible: Bool { tier == .recommended }

    var guidance: SecurityGuidance {
        switch source {
        case .check(let result): result.kind.guidance
        case .leftoverPermissions: PermissionGuidance.leftover
        }
    }

    /// Severity used to order findings inside a tier.
    var severity: SecuritySeverity {
        switch source {
        case .check(let result): result.severity
        case .leftoverPermissions: .medium
        }
    }
}

/// Builds the ordered findings from a report and a permission audit. Pure, so it's cheap to recompute.
enum SecurityFindingBuilder {
    static let leftoverPermissionsID = "permissions.leftover"

    static func findings(report: SecurityReport?, permissions: PermissionAudit?) -> [SecurityFinding] {
        let checks = report?.results.map(finding(for:)) ?? []
        let leftover = leftoverFinding(permissions).map { [$0] } ?? []
        return (checks + leftover).sorted(by: isOrderedBefore)
    }

    static func tier(for result: SecurityCheckResult) -> SecurityTier {
        switch result.isSecure {
        case true?: .ok
        case false?: result.severity >= .high ? .needsAction : .recommended
        case nil: .unknown
        }
    }

    private static func finding(for result: SecurityCheckResult) -> SecurityFinding {
        SecurityFinding(id: "check." + result.kind.rawValue, tier: tier(for: result), source: .check(result))
    }

    private static func leftoverFinding(_ audit: PermissionAudit?) -> SecurityFinding? {
        guard case .entries(let entries) = audit else { return nil }
        let flagged = entries.filter { !$0.flags.isEmpty }
        guard !flagged.isEmpty else { return nil }
        return SecurityFinding(id: leftoverPermissionsID, tier: .recommended, source: .leftoverPermissions(flagged))
    }

    private static func isOrderedBefore(_ lhs: SecurityFinding, _ rhs: SecurityFinding) -> Bool {
        if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
        return lhs.severity > rhs.severity
    }
}

/// Recommendations the user chose to hide, persisted across launches.
struct SecurityDismissalStore {
    static let defaultsKey = "security.dismissedFindings"

    let defaults: UserDefaults

    static var standard: SecurityDismissalStore { SecurityDismissalStore(defaults: .standard) }

    func load() -> Set<String> {
        Set(defaults.stringArray(forKey: Self.defaultsKey) ?? [])
    }

    func save(_ ids: Set<String>) {
        defaults.set(ids.sorted(), forKey: Self.defaultsKey)
    }
}
