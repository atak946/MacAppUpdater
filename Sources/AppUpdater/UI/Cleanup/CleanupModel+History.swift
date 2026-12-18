import Foundation
import MaintenanceCore
import os

private let historyLogger = Logger(subsystem: "com.macappupdater", category: "CleanupHistory")

/// Cleanup history and Put Back.
extension CleanupModel {
    /// The entry of the clean on the result screen, while it still has something to put back.
    var undoableLastClean: CleanupHistoryEntry? {
        guard let id = lastCleanEntryID else { return nil }
        return historyEntries.first { $0.id == id && $0.canPutBack }
    }

    /// Loads the saved history, e.g. when the history sheet opens.
    func loadHistory() async {
        lastRestoreReport = nil
        guard let historyStore else { return }
        historyEntries = await historyStore.entries()
    }

    /// Saves a finished clean; runs for the screen and for unattended cleans.
    func recordHistory(_ result: CleanupResult) async {
        guard let entry = CleanupHistoryEntry(result: result) else {
            lastCleanEntryID = nil
            return
        }
        lastCleanEntryID = entry.id
        guard let historyStore else {
            // No store (tests, previews): keep this session's history in memory only.
            historyEntries = CleanupHistory.recording(entry, into: historyEntries)
            return
        }
        historyEntries = await historyStore.record(entry)
    }

    /// "Undo" on the result screen: puts back everything the last clean moved to the Trash,
    /// then returns to the refreshed review.
    func undoLastClean() async {
        guard let entry = undoableLastClean else { return }
        await putBack(entry)
        dismissResult()
    }

    /// Puts back every restorable item of `entry`.
    func putBack(_ entry: CleanupHistoryEntry) async {
        await restore(entry) { restorer in restorer.putBack(entry) }
    }

    /// Puts back one item of `entry`.
    func putBack(_ item: CleanupHistoryItem, in entry: CleanupHistoryEntry) async {
        guard item.canPutBack else { return }
        await restore(entry) { restorer in restorer.putBack([item.id], in: entry) }
    }

    /// Fire-and-forget wrappers for buttons.
    func startPutBack(_ entry: CleanupHistoryEntry) { Task { await putBack(entry) } }
    func startPutBack(_ item: CleanupHistoryItem, in entry: CleanupHistoryEntry) { Task { await putBack(item, in: entry) } }
    func startUndoLastClean() { Task { await undoLastClean() } }

    private func restore(
        _ entry: CleanupHistoryEntry, _ work: @escaping @Sendable (CleanupRestorer) -> CleanupRestoreReport
    ) async {
        guard !isBusy, entry.canPutBack else { return }
        isRestoring = true
        defer { isRestoring = false }
        let restorer = restorer
        // File moves run off the main actor.
        let outcome = await Task.detached(priority: .userInitiated) { work(restorer) }.value
        for failure in outcome.failed {
            historyLogger.error("Put back failed for \(failure.item.originalPath, privacy: .private): \(String(describing: failure.reason), privacy: .public)")
        }
        lastRestoreReport = outcome.failed.isEmpty ? nil : outcome
        if let historyStore {
            historyEntries = await historyStore.update(outcome.entry)
        } else {
            historyEntries = historyEntries.map { $0.id == outcome.entry.id ? outcome.entry : $0 }
        }
        guard !outcome.restored.isEmpty else { return }
        await rescanQuietly()
        // Show the refreshed report when the review is on screen.
        if case .ready = state { dismissResult() }
    }
}
