import AppUpdaterCore
import Foundation
import os
import Testing
@testable import MaintenanceCore

/// Broken root-owned launchd jobs in a sandboxed stand-in for `/Library`.
@Suite("System launch job cleanup")
struct SystemLaunchJobCleanupTests {
    private let missing = "/nonexistent-\(UUID().uuidString)/OneDrive.app/Contents/MacOS/Updater"

    @Test("broken system agents and daemons are offered, working ones are not")
    func scansSystemFolders() async throws {
        let home = try FakeHome()
        let system = try SystemLibrary()
        defer { system.remove() }
        try system.job("LaunchDaemons/com.example.UpdaterDaemon.plist", label: "com.example.UpdaterDaemon", program: missing)
        try system.job("LaunchAgents/com.example.Reporter.plist", label: "com.example.Reporter", program: missing)
        try system.job("LaunchDaemons/com.example.alive.plist", label: "com.example.alive", program: "/bin/ls")
        try system.job("LaunchDaemons/sub/nested.plist", label: "com.example.nested", program: missing)

        let scanner = FileSystemCleanupScanner(homeDirectory: home.url, systemLibrary: system.url)
        let items = try await scanner.scan(categories: [.brokenLaunchAgents]) { _ in }.items(.brokenLaunchAgents)

        #expect(Set(items.map(\.displayName)) == ["com.example.UpdaterDaemon", "com.example.Reporter"])
        #expect(items.allSatisfy { $0.sizeInBytes > 0 && $0.ownerBundleIdentifier == $0.displayName })
    }

    @Test("without a system library only home is scanned")
    func homeOnlyByDefault() async throws {
        let home = try FakeHome()
        let system = try SystemLibrary()
        defer { system.remove() }
        try system.job("LaunchDaemons/com.example.UpdaterDaemon.plist", label: "com.example.UpdaterDaemon", program: missing)

        let items = try await FileSystemCleanupScanner(homeDirectory: home.url)
            .scan(categories: [.brokenLaunchAgents]) { _ in }.items(.brokenLaunchAgents)

        #expect(items.isEmpty)
    }

    @Test("system jobs go to the Trash in one batch, home items through the remover")
    func cleansSystemJobsInOneBatch() async throws {
        let home = try FakeHome()
        let system = try SystemLibrary()
        defer { system.remove() }
        let daemon = try system.job("LaunchDaemons/a.plist", label: "a", program: missing)
        let agent = try system.job("LaunchAgents/b.plist", label: "b", program: missing)
        let homeAgent = try home.file("Library/LaunchAgents/c.plist")
        let remover = RecordingRemover()
        let trasher = BatchRecordingTrasher()

        let result = await TrashCleaner(homeDirectory: home.url, remover: remover, systemLibrary: system.url, systemTrasher: trasher)
            .clean([daemon, agent, homeAgent].map { item($0) })

        #expect(trasher.batches == [[daemon, agent]])
        #expect(remover.trashed == [homeAgent])
        #expect(result.removed.count == 3)
        #expect(result.failed.isEmpty)
    }

    @Test("only plists directly inside the system launchd folders leave home")
    func refusesOtherSystemPaths() async throws {
        let home = try FakeHome()
        let system = try SystemLibrary()
        defer { system.remove() }
        let nested = try system.job("LaunchDaemons/sub/x.plist", label: "x", program: missing)
        let other = try system.job("Preferences/y.plist", label: "y", program: missing)
        let real = try system.job("LaunchAgents/real.plist", label: "real", program: missing)
        let link = system.url.appendingPathComponent("LaunchDaemons/link.plist")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let trasher = BatchRecordingTrasher()

        let result = await TrashCleaner(homeDirectory: home.url, remover: RecordingRemover(), systemLibrary: system.url, systemTrasher: trasher)
            .clean([nested, other, link].map { item($0) })

        #expect(trasher.batches.isEmpty)
        #expect(result.removed.isEmpty)
        #expect(result.failed.count == 3)
    }

    @Test("a failed or cancelled batch reports every job as failed")
    func batchFailuresAreReported() async throws {
        let home = try FakeHome()
        let system = try SystemLibrary()
        defer { system.remove() }
        let daemon = try system.job("LaunchDaemons/a.plist", label: "a", program: missing)
        let trasher = BatchRecordingTrasher(error: CocoaError(.userCancelled))

        let result = await TrashCleaner(homeDirectory: home.url, remover: RecordingRemover(), systemLibrary: system.url, systemTrasher: trasher)
            .clean([item(daemon)])

        #expect(result.removed.isEmpty)
        #expect(result.failed.map(\.item.url) == [daemon])
    }

    private func item(_ url: URL) -> CleanupItem {
        CleanupItem(url: url, category: .brokenLaunchAgents, displayName: url.lastPathComponent, sizeInBytes: 10)
    }
}

/// A temporary folder standing in for `/Library`.
private struct SystemLibrary {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("SystemLibrary-\(UUID().uuidString)", isDirectory: true)

    init() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    @discardableResult
    func job(_ relativePath: String, label: String, program: String) throws -> URL {
        let file = url.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let plist: [String: Any] = ["Label": label, "Program": program]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: file)
        return file
    }

    func remove() { try? FileManager.default.removeItem(at: url) }
}

/// Records each batch; succeeds with a made-up Trash location unless `error` is set.
private final class BatchRecordingTrasher: Trashing, Sendable {
    private let error: CocoaError?
    private let recorded = OSAllocatedUnfairLock<[[URL]]>(initialState: [])

    init(error: CocoaError? = nil) { self.error = error }

    var batches: [[URL]] { recorded.withLock { $0 } }

    func trashItem(at url: URL) async throws -> URL? {
        try await trashItems(at: [url])[url]?.get()
    }

    func trashItems(at urls: [URL]) async -> [URL: Result<URL?, any Error>] {
        recorded.withLock { $0.append(urls) }
        return Dictionary(uniqueKeysWithValues: urls.map { url in
            let result: Result<URL?, any Error> = error.map { .failure($0) }
                ?? .success(URL(fileURLWithPath: "/Trash/\(url.lastPathComponent)"))
            return (url, result)
        })
    }
}
