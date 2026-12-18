import Foundation
import os

/// Why a developer-tool cleanup (`simctl`, `rustup`, `docker`, `tmutil`) could not remove an item.
/// The descriptions are shown as failure reasons.
public enum ToolCleanupError: Error, Sendable, Equatable, LocalizedError {
    case notInstalled(tool: String)
    case timedOut(tool: String)
    case failedToStart(tool: String, reason: String)
    case commandFailed(tool: String, status: Int32, message: String)
    case invalidItem(String)
    case needsAdministrator
    case administratorDeclined

    public var errorDescription: String? {
        switch self {
        case .notInstalled(let tool): "\(tool) is not installed"
        case .timedOut(let tool): "\(tool) did not finish in time"
        case .failedToStart(let tool, let reason): "\(tool) could not be started: \(reason)"
        case .commandFailed(let tool, let status, let message):
            message.isEmpty ? "\(tool) exited with status \(status)" : "\(tool) failed: \(message)"
        case .invalidItem(let detail): "Not a removable item: \(detail)"
        case .needsAdministrator: "Needs administrator approval"
        case .administratorDeclined: "Administrator approval was cancelled"
        }
    }
}

/// Runs one developer tool by absolute path as the current user (never sudo, no shell), with a
/// timeout and cancellation. Reuses `HomebrewProcessRunner`, which terminates the process on
/// cancellation or timeout; its errors are mapped to `ToolCleanupError` so reasons name the tool.
struct ToolCommand: Sendable {
    /// Folders a GUI app's minimal `PATH` lacks; `docker` and `rustup` look up helpers and plugins there.
    static let extraSearchPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    private static let env = "/usr/bin/env"

    let toolName: String
    let executable: String
    let runner: any HomebrewCommandRunning

    /// Runs `executable arguments`. With `searchPath`, runs through `/usr/bin/env PATH=… executable`
    /// so the tool finds its helpers; arguments are still passed as separate argv entries.
    func run(_ arguments: [String], timeout: Duration, searchPath: [String]? = nil) async throws -> HomebrewCommandOutput {
        let (path, argv) = Self.invocation(executable: executable, arguments: arguments, searchPath: searchPath)
        do {
            return try await runner.run(brewPath: path, arguments: argv, timeout: timeout)
        } catch let error as HomebrewCleanupError {
            throw map(error)
        }
    }

    /// Runs and throws `commandFailed` (with the last output line) on a non-zero exit.
    func runChecked(_ arguments: [String], timeout: Duration, searchPath: [String]? = nil) async throws -> String {
        let result = try await run(arguments, timeout: timeout, searchPath: searchPath)
        guard result.status == 0 else {
            throw ToolCleanupError.commandFailed(
                tool: toolName, status: result.status, message: Self.lastLine(of: result.output)
            )
        }
        return result.output
    }

    static func invocation(executable: String, arguments: [String], searchPath: [String]?) -> (String, [String]) {
        guard let searchPath else { return (executable, arguments) }
        let toolFolder = URL(fileURLWithPath: executable).deletingLastPathComponent().path
        let folders = ([toolFolder] + searchPath).reduce(into: [String]()) { list, folder in
            if !list.contains(folder) { list.append(folder) }
        }
        return (env, ["PATH=" + folders.joined(separator: ":"), executable] + arguments)
    }

    /// Last non-empty output line, used as a short failure reason.
    static func lastLine(of output: String) -> String {
        output.split(whereSeparator: \.isNewline).last.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
    }

    private func map(_ error: HomebrewCleanupError) -> ToolCleanupError {
        switch error {
        case .timedOut: .timedOut(tool: toolName)
        case .failedToStart(let reason): .failedToStart(tool: toolName, reason: reason)
        case .commandFailed(let status, let message): .commandFailed(tool: toolName, status: status, message: message)
        case .notInstalled: .notInstalled(tool: toolName)
        case .notAnOldVersionsFolder, .invalidName: .invalidItem(error.localizedDescription)
        }
    }
}

/// Finds a tool's executable among fixed absolute candidates.
enum ToolLocator {
    static func firstExecutable(
        _ candidates: [String],
        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) -> String? {
        candidates.first(where: isExecutable)
    }

    static var home: URL { FileManager.default.homeDirectoryForCurrentUser }
}

/// Shared per-item loop for tool cleaners: runs `remove` for each item in order, reporting progress
/// and turning thrown errors into `CleanupFailure`s.
enum ToolCleanupLoop {
    static func run(
        _ items: [CleanupItem],
        logger: Logger,
        progress: @escaping @Sendable (CleanupItem, Bool) -> Void,
        remove: (CleanupItem) async throws -> Void
    ) async -> CleanupResult {
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        for item in items {
            do {
                try Task.checkCancellation()
                try await remove(item)
                removed.append(item)
                progress(item, true)
            } catch {
                progress(item, false)
                let reason = reason(for: error)
                logger.error("Removing \(item.displayName, privacy: .public) failed: \(reason, privacy: .public)")
                failed.append(CleanupFailure(item: item, reason: reason))
            }
        }
        logger.info("Removed \(removed.count) items, \(failed.count) failed")
        return CleanupResult(removed: removed, failed: failed)
    }

    static func reason(for error: any Error) -> String {
        if error is CancellationError { return "Cleanup was cancelled" }
        return error.localizedDescription
    }
}
