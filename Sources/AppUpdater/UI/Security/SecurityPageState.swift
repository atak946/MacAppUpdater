import MaintenanceCore
import SwiftUI

/// What the Security inspector shows: a finding, or one app's permissions.
enum SecuritySelection: Hashable {
    case finding(String)
    /// TCC client (bundle identifier or path).
    case app(String)
}

/// Permission list filter (demo `.seg.sm`).
enum SecurityPermissionFilter: Hashable {
    case all
    case flagged
}

/// Ordered, visible content of the page, shared by the list, the inspector and ↑/↓.
@MainActor
struct SecurityPageContent {
    let model: SecurityModel
    let isAllGoodOpen: Bool
    let filter: SecurityPermissionFilter
    let search: String

    var urgent: [SecurityFinding] { model.findings(in: .needsAction) }
    var recommended: [SecurityFinding] { model.findings(in: .recommended).sorted(by: Self.displayOrder) }
    var unknown: [SecurityFinding] { model.findings(in: .unknown).sorted(by: Self.displayOrder) }
    var passing: [SecurityFinding] { model.findings(in: .ok).sorted(by: Self.displayOrder) }

    /// The passing list opens by itself when a check couldn't be read.
    var showsPassingRows: Bool { isAllGoodOpen || !unknown.isEmpty }

    var permissionGroups: [SecurityModel.PermissionGroup] {
        model.permissionGroups(matching: search).compactMap { group in
            let entries = filter == .all ? group.entries : group.entries.filter { !$0.flags.isEmpty }
            return entries.isEmpty ? nil : SecurityModel.PermissionGroup(service: group.service, entries: entries)
        }
        .sorted { lhs, rhs in
            (PrivacyService.displayOrder.firstIndex(of: lhs.service) ?? 99)
                < (PrivacyService.displayOrder.firstIndex(of: rhs.service) ?? 99)
        }
    }

    /// Every selectable item in screen order.
    var selectables: [SecuritySelection] {
        var items = (urgent + recommended).map { SecuritySelection.finding($0.id) }
        if showsPassingRows { items += (unknown + passing).map { .finding($0.id) } }
        var seenApps = Set<String>()
        for entry in permissionGroups.flatMap(\.entries) where seenApps.insert(entry.client).inserted {
            items.append(.app(entry.client))
        }
        return items
    }

    /// The default selection: the most urgent finding.
    var defaultSelection: SecuritySelection? {
        (urgent + recommended + unknown + passing).first.map { .finding($0.id) }
    }

    func finding(_ id: String) -> SecurityFinding? {
        model.findings.first { $0.id == id }
    }

    func entries(forClient client: String) -> [PermissionEntry] {
        model.allPermissions.filter { $0.client == client }
    }

    private static func displayOrder(_ lhs: SecurityFinding, _ rhs: SecurityFinding) -> Bool {
        rank(lhs) < rank(rhs)
    }

    private static func rank(_ finding: SecurityFinding) -> Int {
        guard let kind = finding.checkKind else { return SecurityCheckKind.displayOrder.count }
        return SecurityCheckKind.displayOrder.firstIndex(of: kind) ?? 0
    }
}
