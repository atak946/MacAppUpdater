import Foundation
import Testing
@testable import AppUpdaterCore

private struct FailingRunner: CommandRunner {
    let output: String

    func run(_ executable: String, arguments: [String]) async throws -> String {
        throw UpdaterError.commandFailed(command: executable, status: 1, output: output)
    }
}

private func makeTemporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("uninstall-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

private func runShell(_ command: String) throws -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", command]
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
}

@Suite("Uninstall elevation")
struct UninstallElevationTests {
    @Test("The move command handles quotes in names and never overwrites")
    func movesQuotedNames() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appendingPathComponent("It's \"$HOME\".app")
        let destination = folder.appendingPathComponent("moved.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)

        #expect(try runShell(AdministratorCommand.move(app, to: destination)) == 0)
        #expect(FileManager.default.fileExists(atPath: destination.path))

        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        #expect(try runShell(AdministratorCommand.move(app, to: destination)) != 0)
        #expect(FileManager.default.fileExists(atPath: app.path))
    }

    @Test("The move command refuses a symbolic link")
    func refusesSymbolicLinks() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let real = folder.appendingPathComponent("Real.app")
        let link = folder.appendingPathComponent("Link.app")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        #expect(try runShell(AdministratorCommand.move(link, to: folder.appendingPathComponent("x.app"))) != 0)
    }

    @Test("The kill command spares a process outside the bundle")
    func killSparesForeignProcesses() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30"]
        try process.run()
        defer { process.terminate() }

        let command = AdministratorCommand.kill([process.processIdentifier], in: URL(fileURLWithPath: "/Applications/Foo.app"))
        #expect(try runShell(command) == 0)
        #expect(process.isRunning)
    }

    @Test("Stops a helper running from inside the bundle")
    func stopsBundleHelpers() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appendingPathComponent("Fake.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let source = folder.appendingPathComponent("helper.c")
        let helper = app.appendingPathComponent("helper")
        try "#include <unistd.h>\nint main(void){sleep(60);return 0;}\n".write(to: source, atomically: true, encoding: .utf8)
        try #require(try runShell("/usr/bin/cc '\(source.path)' -o '\(helper.path)'") == 0)
        let process = Process()
        process.executableURL = helper
        try process.run()
        defer { if process.isRunning { process.terminate() } }

        let processes = BundleProcesses(bundle: app)
        #expect(processes.running() == [process.processIdentifier])
        #expect(await processes.stop().isEmpty)
        #expect(processes.running().isEmpty)
    }

    @Test("A dismissed password dialog is a cancellation; other failures are not")
    func mapsCancellation() async {
        await #expect(throws: CocoaError.self) {
            try await AdministratorShell(runner: FailingRunner(output: "execution error: User canceled. (-128)"))
                .run("true", prompt: "p")
        }
        await #expect(throws: UpdaterError.self) {
            try await AdministratorShell(runner: FailingRunner(output: "mv: failed")).run("true", prompt: "p")
        }
    }

    @Test("Recognizes cancellations, also when wrapped")
    func recognizesCancellation() {
        let wrapped = NSError(
            domain: "x", code: 1, userInfo: [NSUnderlyingErrorKey: CocoaError(.userCancelled) as NSError]
        )
        #expect(FileManagerTrasher.isCancellation(CocoaError(.userCancelled)))
        #expect(FileManagerTrasher.isCancellation(wrapped))
        #expect(!FileManagerTrasher.isCancellation(CocoaError(.fileWriteNoPermission)))
    }

    @Test("Resolves the App Management answer")
    func resolvesPermission() {
        #expect(AppManagementPermission.resolve(appBundles: 0, allFiles: 1) == .granted)
        #expect(AppManagementPermission.resolve(appBundles: 1, allFiles: 0) == .granted)
        #expect(AppManagementPermission.resolve(appBundles: 1, allFiles: 1) == .denied)
        #expect(AppManagementPermission.resolve(appBundles: 2, allFiles: 1) == .undetermined)
        #expect(AppManagementPermission.resolve(appBundles: nil, allFiles: nil) == .undetermined)
    }
}
