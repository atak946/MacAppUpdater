import AppKit
import Foundation
import MaintenanceCore
import Observation
import os

/// Drives the Cleanup screen: scan, selection and moving items to the Trash.
@MainActor
@Observable
final class CleanupModel {
    enum State: Equatable {
        case idle
        /// `progress` is 0...1; `category` is the one being scanned, nil before the first report.
        case scanning(progress: Double, category: CleanupCategory?)
        case ready(CleanupScanReport)
        case cleaning
        case finished(CleanupResult)
        case failed(String)
    }

    /// Selection of a whole category.
    enum GroupSelection: Equatable {
        case none
        case some
        case all
    }

    private(set) var state: State = .idle
    /// Latest successful scan; survives cleaning so "Done" can go back to it.
    private(set) var report: CleanupScanReport?
    private(set) var selection: Set<CleanupItem.ID> = []
    /// Categories finished in the running scan, with what each found.
    private(set) var scannedCategories: [CleanupCategory: CleanupScanProgress] = [:]
    /// Items of the running clean, in order, and which of them are done (true = removed).
    private(set) var cleaningItems: [CleanupItem] = []
    private(set) var cleanedItems: [CleanupItem.ID: Bool] = [:]
    /// The previous scan, remembered across launches for the start screen.
    private(set) var lastScan: (date: Date, bytes: Int64)?

    private static let lastScanDateKey = "cleanup.lastScan.date"
    private static let lastScanBytesKey = "cleanup.lastScan.bytes"
    private let defaults: UserDefaults
    /// Finds an installed app by bundle identifier, for item icons.
    @ObservationIgnored var appLocator: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    @ObservationIgnored private var icons: [String: NSImage] = [:]

    /// "Don't Suggest Again" list; excluded items are dropped from every scan, including unattended ones.
    private let exclusions: CleanupExclusionStore
    private let scanner: any CleanupScanning
    private let cleaner: any CleanupPerforming
    private let logger = Logger(subsystem: "com.macappupdater", category: "CleanupModel")
    /// Bumped on every scan or cancel so stale progress callbacks and results are ignored.
    private var generation = 0
    private var scanTask: Task<CleanupScanReport, any Error>?
    /// Called after every clean, e.g. so removed update backups stop offering "Undo".
    @ObservationIgnored var onCleaned: (@MainActor (CleanupResult) async -> Void)?

    // History and Put Back (see CleanupModel+History.swift).
    /// Past cleanups, newest first; empty when no history store was given.
    var historyEntries: [CleanupHistoryEntry] = []
    /// The history entry of the clean shown on the result screen, for "Undo".
    var lastCleanEntryID: CleanupHistoryEntry.ID?
    /// True while items are being put back.
    var isRestoring = false
    /// The latest Put Back that left some items where they were, for the history sheet.
    var lastRestoreReport: CleanupRestoreReport?
    let historyStore: CleanupHistoryStore?
    let restorer: CleanupRestorer

    init(
        scanner: any CleanupScanning,
        cleaner: any CleanupPerforming,
        defaults: UserDefaults = .standard,
        exclusions: CleanupExclusionStore? = nil,
        history: CleanupHistoryStore? = nil,
        restorer: CleanupRestorer = CleanupRestorer()
    ) {
        self.historyStore = history
        self.restorer = restorer
        self.scanner = scanner
        self.cleaner = cleaner
        self.defaults = defaults
        self.exclusions = exclusions ?? CleanupExclusionStore(defaults: defaults)
        if let date = defaults.object(forKey: Self.lastScanDateKey) as? Date {
            lastScan = (date, Int64(defaults.integer(forKey: Self.lastScanBytesKey)))
        }
    }

    /// The owning app's icon, when the app is installed.
    func appIcon(for item: CleanupItem) -> NSImage? {
        guard let bundleID = item.ownerBundleIdentifier, item.category != .removedAppLeftovers else { return nil }
        if let cached = icons[bundleID] { return cached }
        guard let url = appLocator(bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        icons[bundleID] = image
        return image
    }

    /// Bytes found so far in the running scan.
    var scannedBytes: Int64 { scannedCategories.values.reduce(0) { $0 + $1.foundBytes } }

    /// The category being scanned now: the first one in scan order not finished yet.
    var currentScanCategory: CleanupCategory? {
        guard isScanning else { return nil }
        return CleanupCategory.allCases.first { scannedCategories[$0] == nil }
    }

    /// The item being removed now.
    var currentCleaningItem: CleanupItem? {
        cleaningItems.first { cleanedItems[$0.id] == nil }
    }

    // MARK: Derived

    var isScanning: Bool {
        if case .scanning = state { return true }
        return false
    }

    var isBusy: Bool { isScanning || state == .cleaning || isRestoring }

    var selectedItems: [CleanupItem] {
        guard let report else { return [] }
        return report.groups.flatMap(\.items).filter { selection.contains($0.id) }
    }

    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.sizeInBytes } }

    /// True when the selection contains Trash items, which are deleted permanently.
    var selectionIncludesTrash: Bool { selectedItems.contains { $0.category == .trash } }

    func isSelected(_ item: CleanupItem) -> Bool { selection.contains(item.id) }

    func selectionState(of group: CleanupGroup) -> GroupSelection {
        selectionState(of: group.items)
    }

    /// Selection of any subset of items, e.g. one removed app's leftovers.
    func selectionState(of items: [CleanupItem]) -> GroupSelection {
        let count = items.lazy.filter { self.selection.contains($0.id) }.count
        if count == 0 { return .none }
        return count == items.count ? .all : .some
    }

    func selectedSize(of group: CleanupGroup) -> Int64 {
        group.items.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.sizeInBytes }
    }

    // MARK: Selection

    func toggle(_ item: CleanupItem) {
        if selection.contains(item.id) {
            selection = selection.subtracting([item.id])
        } else {
            selection = selection.union([item.id])
        }
    }

    /// Clears the selection of `items`, e.g. "Keep Them" for Trash items.
    func deselect(_ items: [CleanupItem]) {
        selection = selection.subtracting(items.map(\.id))
    }

    /// Selects every item of the group, or clears it when everything is already selected.
    func toggleGroup(_ group: CleanupGroup) {
        toggleItems(group.items)
    }

    /// Selects every one of `items`, or clears them when all are already selected.
    func toggleItems(_ items: [CleanupItem]) {
        let ids = Set(items.map(\.id))
        selection = selectionState(of: items) == .all ? selection.subtracting(ids) : selection.union(ids)
    }

    // MARK: Scanning

    /// Fire-and-forget entry point for buttons.
    func startScan() {
        Task { await scan() }
    }

    /// Scans every category; progress arrives one category at a time.
    func scan() async {
        guard !isBusy else { return }
        generation += 1
        let current = generation
        state = .scanning(progress: 0, category: nil)
        scannedCategories = [:]
        let scanner = scanner
        let onProgress: @Sendable (CleanupScanProgress) -> Void = { [weak self] progress in
            Task { @MainActor in self?.apply(progress, generation: current) }
        }
        let task = Task {
            try await scanner.scan(categories: Set(CleanupCategory.allCases), progress: onProgress)
        }
        scanTask = task
        defer { if current == generation { scanTask = nil } }
        do {
            let report = try await task.value
            guard current == generation, !task.isCancelled else { return }
            show(report)
        } catch {
            guard current == generation, !task.isCancelled, !(error is CancellationError) else { return }
            logger.error("Cleanup scan failed: \(error.localizedDescription, privacy: .public)")
            state = .failed(error.localizedDescription)
        }
    }

    /// Stops a running scan and returns to the previous report, or to the start screen.
    func cancel() {
        guard isScanning else { return }
        generation += 1
        scanTask?.cancel()
        scanTask = nil
        state = report.map(State.ready) ?? .idle
    }

    private func apply(_ progress: CleanupScanProgress, generation: Int) {
        guard generation == self.generation, isScanning else { return }
        scannedCategories[progress.category] = progress
        state = .scanning(progress: min(max(progress.fractionCompleted, 0), 1), category: progress.category)
    }

    private func show(_ scanned: CleanupScanReport) {
        let report = withoutExcluded(scanned)
        self.report = report
        remember(report)
        selection = Self.defaultSelection(for: report)
        state = .ready(report)
    }

    private func remember(_ report: CleanupScanReport) {
        lastScan = (report.scannedAt, report.totalSize)
        defaults.set(report.scannedAt, forKey: Self.lastScanDateKey)
        defaults.set(Int(report.totalSize), forKey: Self.lastScanBytesKey)
    }

    static func defaultSelection(for report: CleanupScanReport) -> Set<CleanupItem.ID> {
        Set(report.groups.filter(\.category.isSelectedByDefault).flatMap(\.items).map(\.id))
    }

    // MARK: Exclusions

    /// "Don't Suggest Again": remembers the item and drops it from the current report and selection.
    func excludeFromSuggestions(_ item: CleanupItem) {
        exclusions.add(item.url)
        guard let report else { return }
        let filtered = withoutExcluded(report)
        self.report = filtered
        selection = selection.intersection(filtered.groups.flatMap(\.items).map(\.id))
        if case .ready = state { state = .ready(filtered) }
    }

    private func withoutExcluded(_ report: CleanupScanReport) -> CleanupScanReport {
        exclusions.exclusions.filtering(report)
    }

    // MARK: Cleaning

    /// Moves the selection to the Trash, then rescans so the report reflects the disk again.
    func cleanSelected() async {
        // Trash first (deleted outright), then the page's order, so progress reads top to bottom.
        let order = [CleanupCategory.trash] + CleanupCategory.displayOrder.filter { $0 != .trash }
        let items = selectedItems.sorted {
            (order.firstIndex(of: $0.category) ?? 99) < (order.firstIndex(of: $1.category) ?? 99)
        }
        guard !items.isEmpty, !isBusy else { return }
        state = .cleaning
        state = .finished(await clean(items))
    }

    /// Categories an unattended run (Shortcuts, scheduled cleanup) may clean: the cache-like defaults.
    /// Logs are preselected on screen too but aren't caches; permanent ones (the Trash, Homebrew
    /// versions) can't be put back, so they need a person to confirm.
    static let unattendedCategories: Set<CleanupCategory> = Set(
        CleanupCategory.allCases.filter { $0.isSelectedByDefault && !$0.isPermanent }
    ).subtracting([.logs])

    /// Shortcuts path: scans `unattendedCategories` and cleans what the screen would preselect.
    /// Returns nil when a scan or clean is already running.
    func cleanUnattended() async throws -> CleanupResult? {
        guard !isBusy else { return nil }
        state = .cleaning
        let scanned: CleanupScanReport
        do {
            scanned = try await scanner.scan(categories: Self.unattendedCategories) { _ in }
        } catch {
            logger.error("Unattended cleanup scan failed: \(error.localizedDescription, privacy: .public)")
            state = report.map(State.ready) ?? .idle
            throw error
        }
        let visible = withoutExcluded(scanned)
        let selected = Self.defaultSelection(for: visible)
        let items = visible.groups
            .filter { Self.unattendedCategories.contains($0.category) }
            .flatMap(\.items)
            .filter { selected.contains($0.id) }
        let result = await clean(items)
        state = .finished(result)
        return result
    }

    /// Moves `items` to the Trash, logs failures and refreshes the report.
    private func clean(_ items: [CleanupItem]) async -> CleanupResult {
        cleaningItems = items
        cleanedItems = [:]
        // The model is main-actor isolated (so Sendable); the closure only lives as long as the run.
        let progress: @Sendable (CleanupItem, Bool) -> Void = { [self] item, removed in
            Task { @MainActor in self.cleanedItems[item.id] = removed }
        }
        let result = items.isEmpty
            ? CleanupResult(removed: [], failed: [])
            : await cleaner.clean(items, progress: progress)
        for failure in result.failed {
            logger.error("Cleanup failed for \(failure.item.url.path, privacy: .public): \(failure.reason, privacy: .public)")
        }
        await recordHistory(result)
        await onCleaned?(result)
        await rescanQuietly()
        return result
    }

    /// "Done" on the result screen: back to the fresh report.
    func dismissResult() {
        state = report.map(State.ready) ?? .idle
    }

    func rescanQuietly() async {
        generation += 1
        do {
            let fresh = withoutExcluded(try await scanner.scan(categories: Set(CleanupCategory.allCases)) { _ in })
            report = fresh
            selection = Self.defaultSelection(for: fresh)
        } catch {
            logger.error("Cleanup rescan failed: \(error.localizedDescription, privacy: .public)")
            report = nil
            selection = []
        }
    }

    #if DEBUG
    /// Shows a canned report so the screen can be reviewed before the engine finds anything.
    func loadSample() {
        guard !isBusy else { return }
        show(CleanupSample.report)
    }
    #endif
}
