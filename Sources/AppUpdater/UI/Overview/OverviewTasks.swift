import AppKit
import AppUpdaterCore
import MaintenanceCore
import SwiftUI

/// How urgent a "Needs you" item is; also the sort order.
enum OverviewTaskSeverity: Int, Comparable {
    /// Red dot: an exploited or important hole.
    case critical
    /// Amber dot: recommended soon.
    case warning
    /// Hollow ring: when convenient.
    case info

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

enum OverviewTaskMedia {
    case app(NSImage)
    case symbol(String)
}

enum OverviewTaskAction {
    /// The update's own install button (confirmations, progress and failures included).
    case install(AvailableUpdate)
    case perform(title: String, isPrimary: Bool, run: @MainActor () -> Void)
}

/// One row of "Needs you": what, why, where it comes from and the single action that handles it.
struct OverviewTask: Identifiable {
    let id: String
    let severity: OverviewTaskSeverity
    let media: OverviewTaskMedia
    let title: String
    let reason: String
    let area: String
    /// Completes "— start with …" in the verdict.
    let lead: String
    let action: OverviewTaskAction
    var isDone = false
}

/// Safe-to-remove space found by the last Cleanup scan (the categories Cleanup pre-selects).
struct OverviewReclaimable {
    let totalBytes: Int64
    /// Largest categories first.
    let parts: [(title: String, bytes: Int64)]

    init?(report: CleanupScanReport?) {
        guard let report else { return nil }
        let groups = report.groups
            .filter(\.category.isSelectedByDefault)
            .filter { $0.totalSize > 0 }
            .sorted { $0.totalSize > $1.totalSize }
        totalBytes = groups.reduce(0) { $0 + $1.totalSize }
        parts = groups.map { ($0.category.title, $0.totalSize) }
    }

    /// "App Caches 17.2 GB · Old Installers 7.4 GB · Logs 2.8 GB"
    var breakdown: String {
        parts.prefix(3).map { "\($0.title) \(OverviewFormat.bytes($0.bytes))" }.joined(separator: " · ")
    }
}

/// Collects the "Needs you" items from every area, most urgent first.
@MainActor
struct OverviewTaskBuilder {
    let viewModel: UpdatesViewModel
    let formulaeModel: FormulaeModel
    let securityModel: SecurityModel
    let cleanupModel: CleanupModel
    let startupModel: StartupModel
    let navigate: (SidebarItem) -> Void

    /// Below this, a cleanup isn't worth asking for.
    private static let reclaimableThreshold: Int64 = 1_000_000_000

    func tasks() -> [OverviewTask] {
        let all = securityUpdateTasks() + securityFindingTasks() + startupTasks()
            + updateTasks() + cleanupTasks() + homebrewTasks()
        let open = all.filter { !$0.isDone }.enumerated().sorted { lhs, rhs in
            lhs.element.severity == rhs.element.severity
                ? lhs.offset < rhs.offset : lhs.element.severity < rhs.element.severity
        }.map(\.element)
        return open + all.filter(\.isDone)
    }

    // MARK: Updates

    private func securityUpdateTasks() -> [OverviewTask] {
        viewModel.updates.filter { $0.securityInfo != nil }.compactMap { update in
            let state = viewModel.installState(for: update)
            let isDone = state == .installed
            var reason = securityReason(update)
            if isDone { reason = String(localized: "Now on \(update.newVersion)") }
            return OverviewTask(
                id: "update.\(update.id)", severity: .critical, media: .app(viewModel.icon(for: update.app)),
                title: String(localized: "Update \(update.app.name)"), reason: reason,
                area: String(localized: "Updates"), lead: String(localized: "the \(update.app.name) security fix"),
                action: .install(update), isDone: isDone
            )
        }
    }

    private func securityReason(_ update: AvailableUpdate) -> String {
        let cves = update.securityInfo?.cveIDs ?? []
        var parts = [cves.first.map { String(localized: "Fixes \($0), a security issue") }
            ?? String(localized: "Fixes a security issue")]
        if let size = viewModel.downloadSizeText(for: update) { parts.append(size) }
        return parts.joined(separator: " · ")
    }

    private func updateTasks() -> [OverviewTask] {
        let regular = viewModel.pendingUpdates.filter { $0.securityInfo == nil }
        guard let first = regular.first else { return [] }
        let names = Self.list(regular.map(\.app.name))
        let title = regular.count == 1
            ? String(localized: "Update \(first.app.name)")
            : String(localized: "Install \(regular.count) updates")
        return [OverviewTask(
            id: "updates.pending", severity: .info, media: .app(viewModel.icon(for: first.app)),
            title: title, reason: names, area: String(localized: "Updates"),
            lead: String(localized: "installing \(regular.count) updates"),
            action: .perform(title: String(localized: "Review…"), isPrimary: false) { navigate(.updates) }
        )]
    }

    private func homebrewTasks() -> [OverviewTask] {
        let outdated = formulaeModel.formulae
        guard !outdated.isEmpty else { return [] }
        return [OverviewTask(
            id: "homebrew.outdated", severity: .info, media: .symbol("terminal"),
            title: String(localized: "Upgrade \(outdated.count) command line tools"),
            reason: Self.list(outdated.map(\.name)), area: String(localized: "Homebrew"),
            lead: String(localized: "the command line tools"),
            action: .perform(title: String(localized: "Review…"), isPrimary: false) { navigate(.commandLineTools) }
        )]
    }

    // MARK: Security

    private func securityFindingTasks() -> [OverviewTask] {
        let urgent = securityModel.findings(in: .needsAction).compactMap(findingTask)
        let recommended = securityModel.findings(in: .recommended)
        guard !recommended.isEmpty else { return urgent }
        let titles = recommended.map(Self.findingTitle)
        let row = OverviewTask(
            id: "security.recommended", severity: .info, media: .symbol("shield"),
            title: recommended.count == 1
                ? String(localized: "Review 1 security recommendation")
                : String(localized: "Review \(recommended.count) security recommendations"),
            reason: Self.list(titles), area: String(localized: "Security"),
            lead: String(localized: "the security recommendations"),
            action: .perform(title: String(localized: "Review…"), isPrimary: false) { navigate(.security) }
        )
        return urgent + [row]
    }

    private func findingTask(_ finding: SecurityFinding) -> OverviewTask? {
        guard case .check(let result) = finding.source else { return nil }
        let turnsOff = result.kind.isSafeWhenOff
        let name = result.kind.title
        let url = finding.guidance.settingsURL
        let model = securityModel
        return OverviewTask(
            id: finding.id, severity: result.severity == .critical ? .critical : .warning, media: .symbol("shield"),
            title: turnsOff ? String(localized: "Turn off \(name)") : String(localized: "Turn on \(name)"),
            reason: finding.guidance.risk, area: String(localized: "Security"),
            lead: turnsOff ? String(localized: "turning off \(name)") : String(localized: "turning on \(name)"),
            action: .perform(
                title: turnsOff ? String(localized: "Turn Off…") : String(localized: "Turn On…"), isPrimary: false
            ) { url == nil ? navigate(.security) : model.openSettings(url) }
        )
    }

    private static func findingTitle(_ finding: SecurityFinding) -> String {
        switch finding.source {
        case .check(let result): result.kind.title
        case .leftoverPermissions: String(localized: "Leftover permissions")
        }
    }

    // MARK: Startup

    private func startupTasks() -> [OverviewTask] {
        let items = startupModel.visibleItems
        let unsigned = items.filter(\.isUnsigned)
        let missing = items.filter { $0.signature == nil }
        var tasks: [OverviewTask] = []
        if let first = unsigned.first {
            tasks.append(OverviewTask(
                id: "startup.unsigned", severity: .warning, media: .symbol("power"),
                title: unsigned.count == 1
                    ? String(localized: "Review 1 unsigned startup item")
                    : String(localized: "Review \(unsigned.count) unsigned startup items"),
                reason: unsigned.count == 1
                    ? String(localized: "\(first.displayName) runs at login and isn’t signed by a known developer")
                    : Self.list(unsigned.map(\.displayName)),
                area: String(localized: "Startup Items"), lead: String(localized: "the unsigned startup item"),
                action: .perform(title: String(localized: "Review…"), isPrimary: false) { navigate(.startup) }
            ))
        }
        if let first = missing.first {
            tasks.append(OverviewTask(
                id: "startup.missing", severity: .info, media: .symbol("power"),
                title: missing.count == 1
                    ? String(localized: "Remove 1 broken startup item")
                    : String(localized: "Remove \(missing.count) broken startup items"),
                reason: String(localized: "\(first.displayName) points to a program that is no longer there"),
                area: String(localized: "Startup Items"), lead: String(localized: "the broken startup items"),
                action: .perform(title: String(localized: "Review…"), isPrimary: false) { navigate(.startup) }
            ))
        }
        return tasks
    }

    // MARK: Cleanup

    private func cleanupTasks() -> [OverviewTask] {
        if case .finished(let result) = cleanupModel.state, result.reclaimedBytes > 0 {
            return [OverviewTask(
                id: "cleanup.done", severity: .info, media: .symbol("paintbrush"),
                title: String(localized: "Clean up junk files"),
                reason: String(localized: "\(OverviewFormat.bytes(result.reclaimedBytes)) freed"),
                area: String(localized: "Cleanup"), lead: "",
                action: .perform(title: "", isPrimary: false) {}, isDone: true
            )]
        }
        guard let reclaimable = OverviewReclaimable(report: cleanupModel.report),
              reclaimable.totalBytes >= Self.reclaimableThreshold else { return [] }
        let size = OverviewFormat.bytes(reclaimable.totalBytes)
        let names = reclaimable.parts.prefix(3).map(\.title).joined(separator: ", ")
        return [OverviewTask(
            id: "cleanup.reclaimable", severity: .info, media: .symbol("paintbrush"),
            title: String(localized: "Clean \(size) of junk"),
            reason: String(localized: "\(names) · rebuilt when needed"), area: String(localized: "Cleanup"),
            lead: String(localized: "cleaning \(size)"),
            action: .perform(title: String(localized: "Clean…"), isPrimary: false) { navigate(.cleanup) }
        )]
    }

    // MARK: Text

    /// "Slack, Figma and 3 more".
    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return String(localized: "\(names[0]) and \(names[1])")
        case 3: return String(localized: "\(names[0]), \(names[1]) and \(names[2])")
        default: return String(localized: "\(names[0]), \(names[1]) and \(names.count - 2) more")
        }
    }
}
