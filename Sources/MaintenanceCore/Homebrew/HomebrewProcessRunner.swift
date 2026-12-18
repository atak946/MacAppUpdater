import Foundation
import os

/// Where the current user's Homebrew lives: the `brew` executable and its prefix
/// (`/opt/homebrew` on Apple Silicon, `/usr/local` on Intel).
public struct HomebrewInstallation: Sendable, Hashable {
    public let brewPath: String
    public let prefix: URL

    public var cellar: URL { prefix.appendingPathComponent("Cellar", isDirectory: true) }
    public var caskroom: URL { prefix.appendingPathComponent("Caskroom", isDirectory: true) }

    public init(brewPath: String, prefix: URL) {
        self.brewPath = brewPath
        self.prefix = prefix.standardizedFileURL
    }

    /// Same candidates as `HomebrewCLI.defaultBrewPaths`, Apple Silicon first.
    public static let defaultBrewPaths = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]

    /// First executable `brew`; its prefix is two levels up (`<prefix>/bin/brew`). Nil when Homebrew is missing.
    public static func locate(
        candidatePaths: [String] = defaultBrewPaths,
        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) -> HomebrewInstallation? {
        guard let path = candidatePaths.first(where: isExecutable) else { return nil }
        let prefix = URL(fileURLWithPath: path).deletingLastPathComponent().deletingLastPathComponent()
        return HomebrewInstallation(brewPath: path, prefix: prefix)
    }
}

/// Exit status and combined stdout/stderr of a finished `brew` run.
public struct HomebrewCommandOutput: Sendable, Equatable {
    public let status: Int32
    public let output: String

    public init(status: Int32, output: String) {
        self.status = status
        self.output = output
    }
}

public enum HomebrewCleanupError: Error, Sendable, Equatable, LocalizedError {
    case notInstalled
    case timedOut
    case failedToStart(String)
    case commandFailed(status: Int32, message: String)
    case notAnOldVersionsFolder
    case invalidName(String)

    public var errorDescription: String? {
        switch self {
        case .notInstalled: "Homebrew is not installed"
        case .timedOut: "Homebrew did not finish in time"
        case .failedToStart(let reason): "Homebrew could not be started: \(reason)"
        case .commandFailed(let status, let message):
            message.isEmpty ? "brew cleanup exited with status \(status)" : "brew cleanup failed: \(message)"
        case .notAnOldVersionsFolder: "Not a Homebrew formula or cask folder"
        case .invalidName(let name): "Invalid Homebrew package name: \(name)"
        }
    }
}

/// Runs `brew` with arguments; injected so tests never call Homebrew.
public protocol HomebrewCommandRunning: Sendable {
    /// Runs `brew` as the current user (never sudo). Throws `CancellationError` when the task is
    /// cancelled and `HomebrewCleanupError.timedOut` after `timeout`; the process is terminated in both cases.
    func run(brewPath: String, arguments: [String], timeout: Duration) async throws -> HomebrewCommandOutput
}

/// `Process`-backed runner. Unlike the shared command runners it terminates `brew` on
/// cancellation or timeout, so a hung Homebrew never blocks a scan or cleanup.
public struct HomebrewProcessRunner: HomebrewCommandRunning {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "HomebrewProcessRunner")
    /// No auto-update (no network), no hints, no colour codes in the parsed output.
    static let environmentOverrides = [
        "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ENV_HINTS": "1",
        "HOMEBREW_NO_COLOR": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1",
    ]

    public init() {}

    public func run(brewPath: String, arguments: [String], timeout: Duration) async throws -> HomebrewCommandOutput {
        try Task.checkCancellation()
        let running = RunningBrew(process: Self.makeProcess(brewPath: brewPath, arguments: arguments))
        let result = try await withTaskCancellationHandler {
            try await running.start(timeout: timeout)
        } onCancel: {
            running.terminate(reason: .cancelled)
        }
        switch running.stopReason {
        case .cancelled: throw CancellationError()
        case .timedOut:
            Self.logger.error("brew \(arguments.first ?? "", privacy: .public) timed out")
            throw HomebrewCleanupError.timedOut
        case nil: return result
        }
    }

    private static func makeProcess(brewPath: String, arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: brewPath)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environmentOverrides) { _, new in new }
        process.standardInput = FileHandle.nullDevice
        process.qualityOfService = .utility
        return process
    }
}

/// One `brew` process; `Process` is not Sendable, so access to it goes through this box.
private final class RunningBrew: @unchecked Sendable {
    enum StopReason { case cancelled, timedOut }

    private let process: Process
    private let reason = OSAllocatedUnfairLock<StopReason?>(initialState: nil)

    init(process: Process) {
        self.process = process
    }

    var stopReason: StopReason? { reason.withLock { $0 } }

    /// Starts the process and waits for it on a background queue (blocking reads stay off the cooperative pool).
    func start(timeout: Duration) async throws -> HomebrewCommandOutput {
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            throw HomebrewCleanupError.failedToStart(error.localizedDescription)
        }
        try? pipe.fileHandleForWriting.close()
        if stopReason != nil { process.terminate() }
        scheduleTimeout(timeout)
        let reader = pipe.fileHandleForReading
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: self.waitForExit(reading: reader))
            }
        }
    }

    /// Blocks until EOF and exit; the pipe is drained first so a chatty `brew` cannot fill it and stall.
    private func waitForExit(reading reader: FileHandle) -> HomebrewCommandOutput {
        let data = reader.readDataToEndOfFile()
        process.waitUntilExit()
        return HomebrewCommandOutput(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    /// Records why the run stopped (first reason wins) and terminates a running process.
    func terminate(reason newReason: StopReason) {
        // A timeout racing a normal exit must not turn a finished run into a failure.
        if newReason == .timedOut, !process.isRunning { return }
        let isFirst = reason.withLock { current -> Bool in
            guard current == nil else { return false }
            current = newReason
            return true
        }
        if isFirst, process.isRunning { process.terminate() }
    }

    private func scheduleTimeout(_ timeout: Duration) {
        let seconds = Double(timeout.components.seconds) + Double(timeout.components.attoseconds) / 1e18
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.terminate(reason: .timedOut)
        }
    }
}
