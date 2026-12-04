import AppKit
import Foundation
import MaintenanceCore
import Observation
import os

/// Drives the Security screen: system health checks, the privacy permissions audit and the
/// recommendations the user chose to hide.
@MainActor
@Observable
final class SecurityModel {
    /// Permissions of one privacy service, for one section of the page.
    struct PermissionGroup: Identifiable {
        let service: PrivacyService
        let entries: [PermissionEntry]
        var id: PrivacyService { service }
    }

    private(set) var report: SecurityReport?
    private(set) var permissions: PermissionAudit?
    private(set) var isChecking = false
    /// True while a check the user started runs: the page shows the per-check progress list.
    private(set) var showsProgress = false
    /// Checks finished in the running pass.
    private(set) var finishedChecks: Set<SecurityCheckKind> = []
    private(set) var isPermissionsAuditDone = false
    private(set) var dismissedIDs: Set<String>

    private let checker: any SecurityChecking
    private let auditor: any PermissionAuditing
    private let dismissals: SecurityDismissalStore
    /// Set when the user opened System Settings from this screen; the next app activation re-checks.
    @ObservationIgnored private var recheckOnActivation = false
    private let logger = Logger(subsystem: "com.macappupdater", category: "SecurityModel")
    @ObservationIgnored private var icons: [URL: NSImage] = [:]
    @ObservationIgnored private var checkTask: Task<Void, Never>?

    init(
        checker: any SecurityChecking,
        auditor: any PermissionAuditing,
        dismissals: SecurityDismissalStore = .standard
    ) {
        self.checker = checker
        self.auditor = auditor
        self.dismissals = dismissals
        self.dismissedIDs = dismissals.load()
    }

    // MARK: Derived

    var score: Int? { report?.score }
    var needsFullDiskAccess: Bool { permissions == .needsFullDiskAccess }
    /// Access is granted but macOS no longer lets apps read the permissions database.
    var isPermissionListUnavailable: Bool { permissions == .unavailable }
    /// No list to count or filter.
    var hidesPermissionList: Bool { needsFullDiskAccess || isPermissionListUnavailable }

    var allPermissions: [PermissionEntry] {
        if case .entries(let entries) = permissions { return entries }
        return []
    }

    /// Granted permissions flagged as unused or held by a removed app.
    var flaggedCount: Int { allPermissions.filter { !$0.flags.isEmpty }.count }

    /// All findings, most urgent first, including hidden ones.
    var findings: [SecurityFinding] {
        SecurityFindingBuilder.findings(report: report, permissions: permissions)
    }

    /// Visible findings of one tier.
    func findings(in tier: SecurityTier) -> [SecurityFinding] {
        findings.filter { $0.tier == tier && !isDismissed($0) }
    }

    /// Recommendations the user hid that still apply.
    var hiddenFindings: [SecurityFinding] { findings.filter(isDismissed) }

    func isDismissed(_ finding: SecurityFinding) -> Bool {
        finding.isDismissible && dismissedIDs.contains(finding.id)
    }

    /// Groups in `PrivacyService` order, filtered by app name or identifier.
    func permissionGroups(matching search: String) -> [PermissionGroup] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let entries = query.isEmpty
            ? allPermissions
            : allPermissions.filter { $0.appName.localizedStandardContains(query) || $0.client.localizedStandardContains(query) }
        let grouped = Dictionary(grouping: entries, by: \.service)
        return PrivacyService.allCases.compactMap { service in
            guard let items = grouped[service], !items.isEmpty else { return nil }
            return PermissionGroup(service: service, entries: items)
        }
    }

    /// App icon, cached; a generic icon for removed apps.
    func icon(for entry: PermissionEntry) -> NSImage {
        guard let url = entry.appURL else {
            return NSImage(systemSymbolName: "questionmark.app.dashed", accessibilityDescription: nil) ?? NSImage()
        }
        if let cached = icons[url] { return cached }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        icons[url] = image
        return image
    }

    // MARK: Actions

    /// Runs the first check when the page opens.
    func runIfNeeded() {
        guard report == nil, !isChecking else { return }
        runCheck()
    }

    /// Runs every check; `showingProgress` swaps the page for the per-check progress list (first run,
    /// "Check Again"), otherwise the current findings stay on screen (re-check after System Settings).
    func runCheck(showingProgress: Bool = true) {
        guard !isChecking else { return }
        isChecking = true
        showsProgress = showingProgress
        finishedChecks = []
        isPermissionsAuditDone = false
        let checker = self.checker
        let auditor = self.auditor
        // The model is main-actor isolated (so Sendable); the closure only lives as long as the run.
        let progress: @Sendable (SecurityCheckResult) -> Void = { [self] result in
            Task { @MainActor in self.finishedChecks.insert(result.kind) }
        }
        checkTask = Task { [weak self] in
            // Tools and SQLite block, so both run off the main actor.
            async let report = Task.detached(priority: .userInitiated) { await checker.runChecks(progress: progress) }.value
            async let audit = Task.detached(priority: .userInitiated) { await auditor.audit() }.value
            let (newReport, newAudit) = await (report, audit)
            guard let self else { return }
            self.report = newReport
            self.permissions = newAudit
            self.isPermissionsAuditDone = true
            self.isChecking = false
            self.showsProgress = false
            self.logger.info("Security check done, score \(newReport.score ?? -1, privacy: .public)")
        }
    }

    /// Runs every check and returns when it is done (screenshots, which need the report up front).
    func runCheckAndWait() async {
        runCheck(showingProgress: false)
        await checkTask?.value
    }

    /// Hides an optional recommendation until restored.
    func dismiss(_ finding: SecurityFinding) {
        guard finding.isDismissible else { return }
        dismissedIDs.insert(finding.id)
        dismissals.save(dismissedIDs)
        logger.info("Hid security recommendation \(finding.id, privacy: .public)")
    }

    /// Shows every hidden recommendation again.
    func restoreDismissed() {
        dismissedIDs = []
        dismissals.save(dismissedIDs)
    }

    /// Opens a System Settings pane and re-checks when the user comes back.
    func openSettings(_ url: URL?) {
        guard let url else { return }
        recheckOnActivation = true
        Self.open(url)
    }

    /// Called when the app becomes active again, e.g. back from System Settings.
    func appDidBecomeActive() {
        guard recheckOnActivation else { return }
        recheckOnActivation = false
        runCheck(showingProgress: false)
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Re-reads permissions only, e.g. after the user granted Full Disk Access.
    func refreshPermissions() {
        guard !isChecking else { return }
        let auditor = self.auditor
        Task { [weak self] in
            let audit = await Task.detached(priority: .userInitiated) { await auditor.audit() }.value
            self?.permissions = audit
        }
    }

    static func open(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.open(url)
    }
}
