import Foundation
import AppUpdaterCore
import Observation
import os

/// Drives the "Command Line Tools" screen: outdated Homebrew formulae and their upgrades.
@MainActor
@Observable
final class FormulaeModel {
    enum State: Equatable {
        case idle
        case unavailable
        case loading
        case loaded
        case failed(String)
    }

    enum UpgradeState: Equatable {
        /// Waiting its turn in a batch (brew upgrades one formula at a time).
        case queued
        case upgrading
        case upgraded
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var formulae: [OutdatedFormula] = []
    private(set) var upgradeStates: [OutdatedFormula.ID: UpgradeState] = [:]
    private(set) var isUpgradingAll = false
    /// Checked formulae for "Upgrade Selected".
    private(set) var selection: Set<OutdatedFormula.ID> = []
    /// Latest brew step per formula ("Downloading …", "Pouring …"), from its `==>` lines.
    private(set) var stages: [OutdatedFormula.ID: String] = [:]
    /// brew's output per formula, newest last (capped).
    private(set) var logs: [OutdatedFormula.ID: [String]] = [:]
    /// Size and progress of the running batch, for the overall bar.
    private(set) var batchTotal = 0
    private(set) var batchDone = 0
    /// Stop was pressed: the formula in flight finishes, queued ones go back to idle.
    private(set) var isStopRequested = false
    /// The formulae of the running batch in run order, for the batch card's queue.
    private(set) var batchIDs: [OutdatedFormula.ID] = []
    /// When `brew outdated` last answered.
    private(set) var lastChecked: Date?
    /// `brew --version` ("4.4.9"), read with every check.
    private(set) var homebrewVersion: String?

    private static let maxLogLines = 400

    private let homebrew: any HomebrewFormulaManaging
    private let logger = Logger(subsystem: "com.macappupdater", category: "FormulaeModel")

    init(homebrew: any HomebrewFormulaManaging = HomebrewCLI()) {
        self.homebrew = homebrew
    }

    var isBusy: Bool {
        state == .loading || isUpgradingAll || upgradeStates.values.contains(.upgrading)
    }

    /// Formulae that can still be upgraded (not pinned, not already done).
    var upgradable: [OutdatedFormula] {
        formulae.filter { !$0.pinned && upgradeStates[$0.id] != .upgraded }
    }

    func upgradeState(for formula: OutdatedFormula) -> UpgradeState? {
        upgradeStates[formula.id]
    }

    func stage(for formula: OutdatedFormula) -> String? { stages[formula.id] }

    func log(for formula: OutdatedFormula) -> [String] { logs[formula.id] ?? [] }

    var isBatchRunning: Bool { isUpgradingAll }

    /// The formula brew is working on right now, if any.
    var currentFormula: OutdatedFormula? {
        formulae.first { upgradeStates[$0.id] == .upgrading }
    }

    /// The running batch's formulae in run order.
    var batchFormulae: [OutdatedFormula] {
        batchIDs.compactMap { id in formulae.first { $0.id == id } }
    }

    // MARK: Selection

    func isSelected(_ formula: OutdatedFormula) -> Bool { selection.contains(formula.id) }

    func toggleSelection(_ formula: OutdatedFormula) {
        guard canSelect(formula) else { return }
        selection = selection.contains(formula.id) ? selection.subtracting([formula.id]) : selection.union([formula.id])
    }

    /// Checks every selectable formula in `list`, or unchecks them all when they already are.
    func toggleAll(_ list: [OutdatedFormula]) {
        let ids = Set(list.filter(canSelect).map(\.id))
        selection = ids.isSubset(of: selection) ? selection.subtracting(ids) : selection.union(ids)
    }

    func clearSelection() { selection = [] }

    func selectionState(of list: [OutdatedFormula]) -> CleanupModel.GroupSelection {
        let ids = list.filter(canSelect).map(\.id)
        let checked = ids.filter(selection.contains).count
        if checked == 0 { return .none }
        return checked == ids.count ? .all : .some
    }

    var selectedFormulae: [OutdatedFormula] { upgradable.filter { selection.contains($0.id) } }

    func canSelect(_ formula: OutdatedFormula) -> Bool {
        !formula.pinned && upgradeStates[formula.id] != .upgraded
    }

    func refresh() async {
        guard homebrew.isAvailable else {
            state = .unavailable
            return
        }
        state = .loading
        let brew = homebrew
        async let version = brew.homebrewVersion()
        let result: Result<[OutdatedFormula], any Error>
        do {
            result = .success(try await brew.outdatedFormulae())
        } catch {
            result = .failure(error)
        }
        homebrewVersion = await version ?? homebrewVersion
        switch result {
        case .success(let outdated):
            formulae = outdated
            upgradeStates = [:]
            stages = [:]
            logs = [:]
            selection = selection.intersection(formulae.map(\.id))
            lastChecked = Date()
            state = .loaded
        case .failure(let error):
            logger.error("brew outdated failed: \(error.localizedDescription, privacy: .public)")
            state = .failed(error.localizedDescription)
        }
    }

    func upgrade(_ formula: OutdatedFormula) async {
        guard upgradeStates[formula.id] != .upgrading else { return }
        guard upgradeStates[formula.id] != .queued || isUpgradingAll else { return }
        guard !formula.pinned else {
            setUpgradeState(.failed(HomebrewError.pinned(formula.name).localizedDescription), for: formula)
            return
        }
        setUpgradeState(.upgrading, for: formula)
        logs = logs.merging([formula.id: []]) { _, new in new }
        stages = stages.merging([formula.id: String(localized: "Starting brew upgrade…")]) { _, new in new }
        let id = formula.id
        let onLine: @Sendable (String) -> Void = { [weak self] line in
            Task { @MainActor in self?.record(line, for: id) }
        }
        do {
            try await homebrew.upgrade(formula.name, onLine: onLine)
            setUpgradeState(.upgraded, for: formula)
            selection.remove(formula.id)
        } catch {
            logger.error("brew upgrade \(formula.name, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            setUpgradeState(.failed(error.localizedDescription), for: formula)
        }
    }

    /// Upgrades sequentially: brew holds a global lock, parallel runs would just fail.
    func upgradeAll() async {
        await runBatch(upgradable)
    }

    func upgradeSelected() async {
        await runBatch(selectedFormulae)
    }

    /// Lets the formula in flight finish and drops the rest of the queue.
    func stopBatch() {
        guard isUpgradingAll else { return }
        isStopRequested = true
    }

    private func runBatch(_ batch: [OutdatedFormula]) async {
        guard !isUpgradingAll, !batch.isEmpty else { return }
        isUpgradingAll = true
        isStopRequested = false
        batchTotal = batch.count
        batchDone = 0
        batchIDs = batch.map(\.id)
        defer {
            isUpgradingAll = false
            isStopRequested = false
            batchIDs = []
        }
        batch.forEach { setUpgradeState(.queued, for: $0) }
        for formula in batch {
            if isStopRequested {
                upgradeStates = upgradeStates.filter { $0.value != .queued }
                break
            }
            await upgrade(formula)
            batchDone += 1
        }
    }

    /// Keeps brew's output and turns its `==> Step` lines into the row's stage text.
    private func record(_ line: String, for id: OutdatedFormula.ID) {
        let lines = (logs[id] ?? []) + [line]
        logs = logs.merging([id: Array(lines.suffix(Self.maxLogLines))]) { _, new in new }
        if line.hasPrefix("==> ") {
            stages = stages.merging([id: String(line.dropFirst(4))]) { _, new in new }
        }
    }

    private func setUpgradeState(_ newState: UpgradeState, for formula: OutdatedFormula) {
        upgradeStates = upgradeStates.merging([formula.id: newState]) { _, new in new }
    }
}
