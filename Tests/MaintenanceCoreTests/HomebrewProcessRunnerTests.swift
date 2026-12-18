import Foundation
import Testing
@testable import MaintenanceCore

/// The runner behind every tool-backed cleanup (Homebrew, simctl, rustup, docker, tmutil).
/// Regression: a finished process once left cleanup waiting forever in `waitUntilExit()`.
@Suite("Tool process runner")
struct HomebrewProcessRunnerTests {
    private let runner = HomebrewProcessRunner()

    @Test("returns the exit status and output of a finished command, many times in a row")
    func finishesRepeatedly() async throws {
        for index in 0..<40 {
            let result = try await runner.run(brewPath: "/bin/echo", arguments: ["run \(index)"], timeout: .seconds(10))
            #expect(result.status == 0)
            #expect(result.output == "run \(index)\n")
        }
    }

    @Test("reports a non-zero exit status and stderr")
    func failingCommand() async throws {
        let result = try await runner.run(
            brewPath: "/bin/sh", arguments: ["-c", "echo oops >&2; exit 3"], timeout: .seconds(10)
        )
        #expect(result.status == 3)
        #expect(result.output == "oops\n")
    }

    @Test("returns when the command exits even if a helper it started keeps the output open")
    func helperHoldingPipe() async throws {
        let started = Date()
        let result = try await runner.run(
            brewPath: "/bin/sh", arguments: ["-c", "sleep 20 & echo done"], timeout: .seconds(30)
        )
        #expect(result.status == 0)
        #expect(result.output.hasPrefix("done"))
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test("times out and terminates a command that runs too long")
    func timeout() async {
        await #expect(throws: HomebrewCleanupError.self) {
            try await runner.run(brewPath: "/bin/sleep", arguments: ["20"], timeout: .milliseconds(300))
        }
    }

    @Test("a missing executable fails to start instead of hanging")
    func missingExecutable() async {
        await #expect(throws: HomebrewCleanupError.self) {
            try await runner.run(brewPath: "/nonexistent/tool", arguments: [], timeout: .seconds(5))
        }
    }
}
