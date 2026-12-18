import Foundation
import Testing
@testable import AppUpdaterCore

@Suite struct LaunchJobLeftoverTests {
    private let id = "com.foo.app"

    @Test func findsSystemJobsWhoseProgramIsInsideTheBundle() async throws {
        try await UninstallSandbox.run { box in
            let app = try box.makeApp(id: id, name: "Foo")
            let program = app.url.appendingPathComponent("Contents/Helpers/Updater.app/Contents/MacOS/Updater").path
            try box.makeSystemPlist("LaunchDaemons/com.foo.UpdaterDaemon.plist", ["Label": "com.foo.UpdaterDaemon", "Program": program])
            try box.makeSystemPlist(
                "LaunchAgents/com.foo.StandaloneUpdater.plist",
                ["Label": "com.foo.StandaloneUpdater", "ProgramArguments": [program, "--check"]]
            )

            let items = box.scanner.scan(bundleIdentifier: id, appName: "Foo", appURL: app.url)

            #expect(Set(items.map(\.kind)) == [.launchDaemon, .launchAgent])
            #expect(items.allSatisfy { $0.confidence == .exact && $0.sizeInBytes > 0 })
        }
    }

    @Test func findsSystemJobLabelledAsAChildOfTheBundleIdentifier() async throws {
        try await UninstallSandbox.run { box in
            let app = try box.makeApp(id: id, name: "Foo")
            try box.makeSystemPlist("LaunchDaemons/helper.plist", ["Label": "\(id).helper", "Program": "/usr/local/bin/foo"])

            let items = box.scanner.scan(bundleIdentifier: id, appName: "Foo", appURL: app.url)

            #expect(items.map(\.kind) == [.launchDaemon])
        }
    }

    @Test func ignoresOtherAppsJobs() async throws {
        try await UninstallSandbox.run { box in
            let app = try box.makeApp(id: id, name: "Foo")
            try box.makeSystemPlist("LaunchDaemons/com.foo.app2.plist", ["Label": "com.foo.app2", "Program": "/Applications/Foo2.app/Contents/MacOS/x"])
            // A sibling bundle whose path starts with the app's path must not match.
            let sibling = app.url.deletingPathExtension().path + " Pro.app/Contents/MacOS/x"
            try box.makeSystemPlist("LaunchAgents/com.other.plist", ["Label": "com.other", "Program": sibling])
            try box.makeSystemPlist("LaunchAgents/com.relative.plist", ["Label": "com.relative", "Program": "Foo.app/Contents/MacOS/x"])

            #expect(box.scanner.scan(bundleIdentifier: id, appName: "Foo", appURL: app.url).isEmpty)
        }
    }

    @Test func withoutTheBundleOnlyTheExactLabelMatches() async throws {
        try await UninstallSandbox.run { box in
            let child = try box.makePlist("LaunchAgents/\(id).helper.plist", ["Label": "\(id).helper"])
            let exact = try box.makePlist("LaunchAgents/\(id).plist", ["Label": id])

            #expect(throws: UninstallError.self) {
                try box.scanner.validate(child, bundleIdentifier: id, appName: "")
            }
            #expect(try box.scanner.validate(exact, bundleIdentifier: id, appName: "").kind == .launchAgent)
        }
    }

    @Test func findsUserAgentWithAnyNameWhenItRunsTheApp() async throws {
        try await UninstallSandbox.run { box in
            let app = try box.makeApp(id: id, name: "Foo")
            try box.makePlist(
                "LaunchAgents/com.vendor.launcher.plist",
                ["Label": "com.vendor.launcher", "Program": app.url.appendingPathComponent("Contents/MacOS/Foo").path]
            )

            let items = box.scanner.scan(bundleIdentifier: id, appName: "Foo", appURL: app.url)

            #expect(items.map(\.kind) == [.launchAgent])
        }
    }

    @Test func refusesSymlinkedSystemJob() async throws {
        try await UninstallSandbox.run { box in
            let app = try box.makeApp(id: id, name: "Foo")
            let real = try box.makeSystemPlist("LaunchAgents/real.plist", ["Label": id])
            let link = box.systemLibrary.appendingPathComponent("LaunchDaemons/link.plist")
            try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

            #expect(throws: UninstallError.self) {
                try box.scanner.validate(link, bundleIdentifier: id, appName: "Foo", appURL: app.url)
            }
        }
    }
}

@Suite struct LaunchJobUninstallTests {
    private let id = "com.foo.app"

    @Test func uninstallTrashesSystemJobsAfterTheBundle() async throws {
        try await UninstallSandbox.run { box in
            let app = try box.makeApp(id: id, name: "Foo")
            let daemon = try box.makeSystemPlist(
                "LaunchDaemons/com.foo.UpdaterDaemon.plist",
                ["Label": "com.foo.UpdaterDaemon", "Program": app.url.appendingPathComponent("Contents/MacOS/Updater").path]
            )
            let trasher = RecordingTrasher(trashDirectory: box.trash)
            let sut = AppUninstaller(
                scanner: box.scanner,
                runningChecker: FakeRunningChecker(running: []),
                trasher: trasher,
                protectedBundleIdentifiers: [],
                signatureVerifier: BundleTeamStubVerifier(teams: [:]),
                duplicateFinder: FixedDuplicateFinder(bundles: [])
            )

            let plan = try await sut.scan(app)
            #expect(plan.defaultSelection.contains(daemon.standardizedFileURL))
            let report = try await sut.uninstall(plan, selected: plan.defaultSelection)

            #expect(report.succeeded)
            #expect(trasher.trashedURLs.map(\.path) == [app.url.standardizedFileURL.path, daemon.standardizedFileURL.path])
            #expect(!FileManager.default.fileExists(atPath: daemon.path))
        }
    }
}

@Suite struct LaunchdJobLocationTests {
    private let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)

    @Test func daemonsLoadInTheSystemDomain() throws {
        let job = try #require(LaunchdJobLocation(plist: URL(fileURLWithPath: "/Library/LaunchDaemons/a.plist"), home: home, uid: 501))
        #expect(job.domain == "system")
        #expect(job.isSystemDomain)
    }

    @Test func agentsLoadInTheUsersGuiDomain() throws {
        for path in ["/Library/LaunchAgents/a.plist", "/Users/someone/Library/LaunchAgents/a.plist"] {
            let job = try #require(LaunchdJobLocation(plist: URL(fileURLWithPath: path), home: home, uid: 501))
            #expect(job.domain == "gui/501")
            #expect(!job.isSystemDomain)
        }
    }

    @Test func otherFilesAreNotJobs() {
        for path in ["/Library/LaunchDaemons/sub/a.plist", "/Library/Preferences/a.plist", "/Library/LaunchDaemons/a.txt"] {
            #expect(LaunchdJobLocation(plist: URL(fileURLWithPath: path), home: home, uid: 501) == nil)
        }
    }
}

@Suite struct AdministratorTrashCommandTests {
    @Test func moveItemQuotesPathsAndHandsTheItemToTheUser() {
        let command = AdministratorCommand.moveItem(
            URL(fileURLWithPath: "/Library/LaunchDaemons/it's.plist"),
            to: URL(fileURLWithPath: "/Users/u/.Trash/it's 1234.plist"),
            owner: 501
        )
        #expect(command.contains("[ ! -L '/Library/LaunchDaemons/it'\\''s.plist' ]"))
        #expect(command.contains("[ ! -e '/Users/u/.Trash/it'\\''s 1234.plist' ]"))
        #expect(command.hasSuffix("/usr/sbin/chown -R -P 501 '/Users/u/.Trash/it'\\''s 1234.plist'"))
    }

    @Test func bootoutToleratesUnloadedJobs() throws {
        let job = try #require(LaunchdJobLocation(plist: URL(fileURLWithPath: "/Library/LaunchDaemons/a.plist")))
        #expect(AdministratorCommand.bootout(job) == "(/bin/launchctl bootout 'system' '/Library/LaunchDaemons/a.plist' >/dev/null 2>&1 || true); ")
    }

    @Test func permissionDeniedIsRecognised() {
        #expect(FileManagerTrasher.isPermissionDenied(CocoaError(.fileWriteNoPermission)))
        #expect(FileManagerTrasher.isPermissionDenied(NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))))
        let wrapped = NSError(
            domain: NSCocoaErrorDomain, code: CocoaError.fileWriteUnknown.rawValue,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))]
        )
        #expect(FileManagerTrasher.isPermissionDenied(wrapped))
        #expect(!FileManagerTrasher.isPermissionDenied(CocoaError(.fileNoSuchFile)))
        #expect(!FileManagerTrasher.isPermissionDenied(CocoaError(.userCancelled)))
    }
}
