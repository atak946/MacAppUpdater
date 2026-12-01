import MaintenanceCore
import SwiftUI

/// The items of one removed app: everything named after the same bundle identifier.
struct CleanupOwnerSection: Identifiable, Equatable {
    var id: String { bundleIdentifier }
    let bundleIdentifier: String
    let items: [CleanupItem]
    var totalSize: Int64 { items.reduce(0) { $0 + $1.sizeInBytes } }

    /// Sections ordered by total size (largest first); items keep their order. Items without an
    /// owner are grouped under their own name so nothing is hidden.
    static func sections(of items: [CleanupItem]) -> [CleanupOwnerSection] {
        let grouped = Dictionary(grouping: items) { $0.ownerBundleIdentifier ?? $0.displayName }
        let order = items.map { $0.ownerBundleIdentifier ?? $0.displayName }
        var seen = Set<String>()
        return order.filter { seen.insert($0).inserted }
            .map { CleanupOwnerSection(bundleIdentifier: $0, items: grouped[$0] ?? []) }
            .sorted { lhs, rhs in
                lhs.totalSize != rhs.totalSize ? lhs.totalSize > rhs.totalSize : lhs.bundleIdentifier < rhs.bundleIdentifier
            }
    }
}
