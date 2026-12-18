import Foundation
import os

/// Deletes Time Machine local snapshots with `tmutil deletelocalsnapshots <date>`. Permanent.
///
/// It first runs as the current user. Snapshots still listed afterwards are retried once, all
/// together, through the standard macOS administrator prompt (`osascript … with administrator
/// privileges`, the same mechanism as `OsascriptAdministratorRunner`). Whether a snapshot is gone is
/// decided by listing the snapshots again, not by exit codes.
public struct LocalSnapshotCleaner: CleanupPerforming {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "LocalSnapshotCleaner")
    private static let osascript = "/usr/bin/osascript"
    public static let defaultTimeout: Duration = .seconds(180)
    /// The administrator prompt waits for the user.
    public static let administratorTimeout: Duration = .seconds(600)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration
    private let asksForAdministrator: Bool

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = LocalSnapshotCleaner.defaultTimeout,
        asksForAdministrator: Bool = true
    ) {
        self.runner = runner
        self.timeout = timeout
        self.asksForAdministrator = asksForAdministrator
    }

    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    public func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        let dated = items.map { ($0, LocalSnapshotParser.datePart(of: $0)) }
        let dates = dated.compactMap { $0.1 }
        let reasons = dates.isEmpty ? [:] : await delete(dates)
        return Self.result(dated, reasons: reasons, progress: progress)
    }

    // MARK: Helpers

    /// Deletes `dates`; returns a failure reason for each date whose snapshot is still there.
    private func delete(_ dates: [String]) async -> [String: String] {
        let tmutil = ToolCommand(toolName: "tmutil", executable: LiveLocalSnapshotPrefetcher.tmutil, runner: runner)
        for date in dates {
            do {
                _ = try await tmutil.runChecked(["deletelocalsnapshots", date], timeout: timeout)
            } catch is CancellationError {
                return failAll(await remainingDates(of: dates), reason: ToolCleanupLoop.reason(for: CancellationError()))
            } catch {
                Self.logger.notice("tmutil as user failed for \(date, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        var remaining = await remainingDates(of: dates)
        guard !remaining.isEmpty else { return [:] }
        Self.logger.notice("\(remaining.count) snapshots need administrator approval")
        guard asksForAdministrator else {
            return failAll(remaining, reason: ToolCleanupError.needsAdministrator.localizedDescription)
        }
        let adminReason = await deleteAsAdministrator(remaining)
        remaining = await remainingDates(of: remaining)
        return failAll(remaining, reason: adminReason ?? ToolCleanupError.needsAdministrator.localizedDescription)
    }

    /// One administrator prompt for all dates. Returns a reason when the prompt failed or was cancelled.
    private func deleteAsAdministrator(_ dates: [String]) async -> String? {
        let shell = Self.administratorShellCommand(for: dates)
        let command = ToolCommand(toolName: "osascript", executable: Self.osascript, runner: runner)
        do {
            let output = try await command.run(
                ["-e", AdministratorScript.appleScriptSource(for: shell)], timeout: Self.administratorTimeout
            )
            guard output.status != 0 else { return nil }
            if output.output.contains("-128") { return ToolCleanupError.administratorDeclined.localizedDescription }
            Self.logger.error("Administrator tmutil failed: \(output.output, privacy: .public)")
            return ToolCleanupError.commandFailed(
                tool: "tmutil", status: output.status, message: ToolCommand.lastLine(of: output.output)
            ).localizedDescription
        } catch {
            return ToolCleanupLoop.reason(for: error)
        }
    }

    /// `'/usr/bin/tmutil' 'deletelocalsnapshots' '<date>'` per date, joined with `;` so every date is tried.
    /// Dates are validated digits and dashes, and still single-quoted.
    static func administratorShellCommand(for dates: [String]) -> String {
        dates.filter(LocalSnapshotParser.isValidDate).map { date in
            [LiveLocalSnapshotPrefetcher.tmutil, "deletelocalsnapshots", date].map { "'\($0)'" }.joined(separator: " ")
        }
        .joined(separator: "; ")
    }

    /// Dates among `dates` whose snapshot is still listed; when listing fails, all of them count as remaining.
    private func remainingDates(of dates: [String]) async -> [String] {
        guard let names = try? await LiveLocalSnapshotPrefetcher.snapshotNames(runner: runner, timeout: timeout) else {
            return dates
        }
        let listed = Set(names.compactMap(LocalSnapshotParser.datePart(ofSnapshot:)))
        return dates.filter(listed.contains)
    }

    private func failAll(_ dates: [String], reason: String) -> [String: String] {
        Dictionary(dates.map { ($0, reason) }, uniquingKeysWith: { first, _ in first })
    }

    private static func result(
        _ dated: [(CleanupItem, String?)], reasons: [String: String],
        progress: @Sendable (CleanupItem, Bool) -> Void
    ) -> CleanupResult {
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        for (item, date) in dated {
            let reason: String? = if let date {
                reasons[date]
            } else {
                ToolCleanupError.invalidItem(item.displayName).localizedDescription
            }
            if let reason {
                failed.append(CleanupFailure(item: item, reason: reason))
                progress(item, false)
            } else {
                removed.append(item)
                progress(item, true)
            }
        }
        logger.info("Removed \(removed.count) local snapshots, \(failed.count) failed")
        return CleanupResult(removed: removed, failed: failed)
    }
}
