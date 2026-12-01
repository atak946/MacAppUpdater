import Foundation
import MaintenanceCore

/// One "Move to Trash" run on the Disk Usage screen: what was asked for, and how each item went.
/// The sheet reads it from review through progress to the summary.
struct DiskUsageTrashJob: Identifiable {
    enum Phase: Equatable {
        /// Waiting for the user to confirm the list.
        case review
        case running
        case finished
    }

    enum Status: Equatable {
        case waiting
        case moving
        case done
        case failed(String)
        /// Not attempted: the run was stopped first.
        case skipped
    }

    struct Entry: Identifiable {
        let node: DiskUsageNode
        let status: Status
        var id: String { node.id }

        func with(_ status: Status) -> Entry { Entry(node: node, status: status) }
    }

    let id: UUID
    let entries: [Entry]
    let phase: Phase
    /// Stop was pressed; the item in flight finishes, the rest are skipped.
    let isStopRequested: Bool

    init(nodes: [DiskUsageNode]) {
        self.init(id: UUID(), entries: nodes.map { Entry(node: $0, status: .waiting) }, phase: .review, isStopRequested: false)
    }

    private init(id: UUID, entries: [Entry], phase: Phase, isStopRequested: Bool) {
        self.id = id
        self.entries = entries
        self.phase = phase
        self.isStopRequested = isStopRequested
    }

    // MARK: Copies

    func with(phase: Phase) -> DiskUsageTrashJob {
        DiskUsageTrashJob(id: id, entries: entries, phase: phase, isStopRequested: isStopRequested)
    }

    func requestingStop() -> DiskUsageTrashJob {
        DiskUsageTrashJob(id: id, entries: entries, phase: phase, isStopRequested: true)
    }

    func setting(_ status: Status, at index: Int) -> DiskUsageTrashJob {
        guard entries.indices.contains(index) else { return self }
        var updated = entries
        updated[index] = entries[index].with(status)
        return DiskUsageTrashJob(id: id, entries: updated, phase: phase, isStopRequested: isStopRequested)
    }

    /// Marks every item still waiting as skipped.
    func skippingRest() -> DiskUsageTrashJob {
        let updated = entries.map { $0.status == .waiting ? $0.with(.skipped) : $0 }
        return DiskUsageTrashJob(id: id, entries: updated, phase: phase, isStopRequested: isStopRequested)
    }

    // MARK: Derived

    var totalBytes: Int64 { entries.reduce(0) { $0 + $1.node.sizeInBytes } }

    var movedBytes: Int64 { entries.filter { $0.status == .done }.reduce(0) { $0 + $1.node.sizeInBytes } }

    var movedCount: Int { entries.count { $0.status == .done } }

    var failures: [Entry] { entries.filter { if case .failed = $0.status { true } else { false } } }

    var skippedCount: Int { entries.count { $0.status == .skipped } }

    /// Items with an outcome (moved, failed or skipped).
    var processedCount: Int { entries.count { $0.status != .waiting && $0.status != .moving } }

    /// 0...1 over the items handled so far.
    var fraction: Double {
        entries.isEmpty ? 0 : Double(processedCount) / Double(entries.count)
    }

    var current: Entry? { entries.first { $0.status == .moving } }
}
