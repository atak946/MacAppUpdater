import Foundation
import Testing
@testable import MaintenanceCore

// MARK: - Homebrew old versions parser

@Suite("Homebrew old versions parser")
struct HomebrewOldVersionsParserTests {
    private let installation = HomebrewInstallation(
        brewPath: "/opt/homebrew/bin/brew", prefix: URL(fileURLWithPath: "/opt/homebrew")
    )

    @Test("Cellar and Caskroom lines are parsed, everything else is skipped")
    func parsesRemovalLines() {
        let output = """
        Would remove: /opt/homebrew/Cellar/mtr/0.96 (13 files, 256.3KB)
        Would remove: /opt/homebrew/Cellar/node/22.1.0 (2,345 files, 98.7MB)
        Would remove: /opt/homebrew/Caskroom/firefox/120.0 (1 file, 64B)
        Warning: Skipping python@3.12: most recent version 3.12.8 not installed
        Would remove: ~/Library/Caches/Homebrew/node--22.1.0.arm64_sonoma.bottle.tar.gz (20.1MB)
        Would remove: /Users/someone/Library/Caches/Homebrew/downloads/abc--mtr-0.95.tar.gz (120KB)
        Would remove (broken link): /opt/homebrew/lib/libfoo.dylib
        Would remove: /opt/homebrew/Library/Homebrew/vendor/portable-ruby/3.3.5 (1,234 files, 34.6MB)
        Would remove: /opt/homebrew/Cellar/mtr/0.96/bin (2 files, 100KB)
        ==> This operation would free approximately 133.4MB of disk space.
        """
        let versions = HomebrewOldVersionsParser.parse(output, installation: installation)

        #expect(versions.map(\.name) == ["mtr", "node", "firefox"])
        #expect(versions.map(\.kind) == [.formula, .formula, .cask])
        #expect(versions[0].versionFolder.path == "/opt/homebrew/Cellar/mtr/0.96")
        #expect(versions[0].reportedBytes == Int64(256.3 * 1024))
        #expect(versions[2].versionFolder.path == "/opt/homebrew/Caskroom/firefox/120.0")
        #expect(versions[2].reportedBytes == 64)
    }

    @Test("Lines that are not removals or point outside Homebrew give nothing", arguments: [
        "Warning: Skipping mtr: most recent version 0.96 not installed",
        "Would remove (broken link): /opt/homebrew/Cellar/mtr/0.95",
        "==> Pruning old versions",
        "Would remove: ~/Library/Caches/Homebrew/mtr--0.95.bottle.tar.gz (120KB)",
        "Would remove: /opt/homebrew/Library/Homebrew/vendor/portable-ruby/3.3.5 (1,234 files, 34.6MB)",
        "Would remove: /usr/local/Cellar/mtr/0.95 (13 files, 256.3KB)",
        "Would remove: /opt/homebrew/Cellar/-rf/1.0 (1 file, 1KB)",
        "Would remove: /opt/homebrew/Cellar/mtr/.. (1 file, 1KB)",
        "",
    ])
    func skipsUnrelatedLines(line: String) {
        #expect(HomebrewOldVersionsParser.parseLine(line, installation: installation) == nil)
    }

    @Test("A removal line without details still parses, without a reported size")
    func parsesLineWithoutDetails() {
        let version = HomebrewOldVersionsParser.parseLine(
            "Would remove: /opt/homebrew/Cellar/mtr/0.95", installation: installation
        )
        #expect(version?.name == "mtr")
        #expect(version?.reportedBytes == nil)
    }

    @Test("Sizes use binary units and the last comma-separated token")
    func parsesSizes() {
        #expect(HomebrewOldVersionsParser.parseSize("13 files, 256.3KB") == Int64(256.3 * 1024))
        #expect(HomebrewOldVersionsParser.parseSize("2,345 files, 98.7MB") == Int64(98.7 * 1024 * 1024))
        #expect(HomebrewOldVersionsParser.parseSize("64B") == 64)
        #expect(HomebrewOldVersionsParser.parseSize("1 file, 1.5GB") == Int64(1.5 * 1024 * 1024 * 1024))
        #expect(HomebrewOldVersionsParser.parseSize("1 file") == nil)
        #expect(HomebrewOldVersionsParser.parseSize("12XB") == nil)
    }

    @Test("Versions are grouped per package in first-seen order; formula and cask stay apart")
    func groupsPerPackage() {
        let output = """
        Would remove: /opt/homebrew/Cellar/mtr/0.94 (13 files, 250KB)
        Would remove: /opt/homebrew/Cellar/node/21.0.0 (2,000 files, 90MB)
        Would remove: /opt/homebrew/Cellar/mtr/0.95 (13 files, 256KB)
        Would remove: /opt/homebrew/Caskroom/mtr/1.0 (1 file, 1MB)
        """
        let groups = HomebrewOldVersionsParser.grouped(
            HomebrewOldVersionsParser.parse(output, installation: installation)
        )

        #expect(groups.count == 3)
        #expect(groups[0].map(\.versionFolder.lastPathComponent) == ["0.94", "0.95"])
        #expect(groups[1].map(\.name) == ["node"])
        #expect(groups[2].map(\.kind) == [.cask])
    }

    @Test("Display name counts old versions")
    func displayName() {
        #expect(HomebrewOldVersionsParser.displayName(name: "mtr", versionCount: 1) == "mtr — 1 old version")
        #expect(HomebrewOldVersionsParser.displayName(name: "node", versionCount: 3) == "node — 3 old versions")
    }
}

// MARK: - Homebrew provider and cleaner (fake runner, no brew)

/// Records `brew` invocations and answers with a canned result.
private final class FakeBrewRunner: HomebrewCommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [[String]] = []
    private let output: HomebrewCommandOutput

    init(output: HomebrewCommandOutput = HomebrewCommandOutput(status: 0, output: "")) {
        self.output = output
    }

    var recordedArguments: [[String]] { lock.withLock { calls } }

    func run(brewPath: String, arguments: [String], timeout: Duration) async throws -> HomebrewCommandOutput {
        lock.withLock { calls.append(arguments) }
        return output
    }
}

@Suite("Homebrew old versions provider and cleaner")
struct HomebrewOldVersionsCleanerTests {
    /// A prefix that never exists, so folder sizes fall back to the sizes brew printed.
    private let installation = HomebrewInstallation(
        brewPath: "/nonexistent-brew/bin/brew",
        prefix: URL(fileURLWithPath: "/nonexistent-brew-\(UUID().uuidString)")
    )

    private func item(_ url: URL, category: CleanupCategory = .homebrewOldVersions) -> CleanupItem {
        CleanupItem(url: url, category: category, displayName: url.lastPathComponent, sizeInBytes: 1)
    }

    @Test("Provider makes one item per package with reported sizes and display names")
    func providerGroupsItems() async throws {
        let cellar = installation.cellar.path
        let caskroom = installation.caskroom.path
        let output = """
        Would remove: \(cellar)/mtr/0.94 (13 files, 1KB)
        Would remove: \(cellar)/mtr/0.95 (13 files, 2KB)
        Would remove: \(caskroom)/firefox/120.0 (1 file, 4KB)
        Warning: Skipping python@3.12: most recent version 3.12.8 not installed
        """
        let runner = FakeBrewRunner(output: HomebrewCommandOutput(status: 0, output: output))
        let installation = self.installation
        let provider = LiveHomebrewOldVersionsProvider(runner: runner, locate: { installation })

        let snapshot = try #require(try await provider.snapshot())

        #expect(runner.recordedArguments == [["cleanup", "--dry-run"]])
        #expect(snapshot.items.map(\.displayName) == ["mtr — 2 old versions", "firefox — 1 old version"])
        #expect(snapshot.items.map(\.sizeInBytes) == [3 * 1024, 4 * 1024])
        #expect(snapshot.items[0].url.path == installation.cellar.appendingPathComponent("mtr").path)
        #expect(snapshot.items[1].url.path == installation.caskroom.appendingPathComponent("firefox").path)
        #expect(snapshot.items.allSatisfy { $0.category == .homebrewOldVersions })
    }

    @Test("Provider returns nil without Homebrew and throws when brew fails")
    func providerMissingOrFailing() async throws {
        let missing = LiveHomebrewOldVersionsProvider(runner: FakeBrewRunner(), locate: { nil })
        #expect(try await missing.snapshot() == nil)

        let installation = self.installation
        let failing = LiveHomebrewOldVersionsProvider(
            runner: FakeBrewRunner(output: HomebrewCommandOutput(status: 1, output: "Error: boom")),
            locate: { installation }
        )
        await #expect(throws: HomebrewCleanupError.commandFailed(status: 1, message: "Error: boom")) {
            _ = try await failing.snapshot()
        }
    }

    @Test("Package name is the folder name directly under Cellar or Caskroom")
    func packageNameAccepted() throws {
        let formula = item(installation.cellar.appendingPathComponent("mtr", isDirectory: true))
        let cask = item(installation.caskroom.appendingPathComponent("firefox", isDirectory: true))
        #expect(try HomebrewOldVersionsCleaner.packageName(of: formula, installation: installation) == "mtr")
        #expect(try HomebrewOldVersionsCleaner.packageName(of: cask, installation: installation) == "firefox")
    }

    @Test("Package name rejects a wrong category")
    func packageNameRejectsCategory() {
        let wrong = item(installation.cellar.appendingPathComponent("mtr"), category: .userCaches)
        #expect(throws: HomebrewCleanupError.notAnOldVersionsFolder) {
            try HomebrewOldVersionsCleaner.packageName(of: wrong, installation: installation)
        }
    }

    @Test("Package name rejects paths outside Cellar and Caskroom", arguments: [
        "Library/Caches/mtr", "Cellar/mtr/0.96", "Cellar", "bin/mtr",
    ])
    func packageNameRejectsPath(relativePath: String) {
        let outside = item(installation.prefix.appendingPathComponent(relativePath))
        #expect(throws: HomebrewCleanupError.notAnOldVersionsFolder) {
            try HomebrewOldVersionsCleaner.packageName(of: outside, installation: installation)
        }
    }

    @Test("Package name rejects names that look like options")
    func packageNameRejectsDash() {
        let dashed = item(installation.cellar.appendingPathComponent("-rf"))
        #expect(throws: HomebrewCleanupError.invalidName("-rf")) {
            try HomebrewOldVersionsCleaner.packageName(of: dashed, installation: installation)
        }
    }

    @Test("Cleaner runs brew cleanup -- <name> per item and reports failures")
    func cleanerRunsPerPackage() async {
        let runner = FakeBrewRunner()
        let installation = self.installation
        let cleaner = HomebrewOldVersionsCleaner(runner: runner, locate: { installation })
        let good = item(installation.cellar.appendingPathComponent("mtr"))
        let bad = item(installation.prefix.appendingPathComponent("elsewhere/node"))

        let result = await cleaner.clean([good, bad])

        #expect(runner.recordedArguments == [["cleanup", "--", "mtr"]])
        #expect(result.removed == [good])
        #expect(result.failed.map(\.item) == [bad])
    }

    @Test("Cleaner fails every item when Homebrew is missing")
    func cleanerWithoutHomebrew() async {
        let runner = FakeBrewRunner()
        let cleaner = HomebrewOldVersionsCleaner(runner: runner, locate: { nil })
        let target = item(installation.cellar.appendingPathComponent("mtr"))

        let result = await cleaner.clean([target])

        #expect(runner.recordedArguments.isEmpty)
        #expect(result.removed.isEmpty)
        #expect(result.failed.map(\.item) == [target])
    }
}

// MARK: - Simulators

@Suite("Simulator inventory parser")
struct SimulatorInventoryParserTests {
    private static let ios170 = "com.apple.CoreSimulator.SimRuntime.iOS-17-0"
    private static let ios172 = "com.apple.CoreSimulator.SimRuntime.iOS-17-2"
    private static let ios175 = "com.apple.CoreSimulator.SimRuntime.iOS-17-5"
    private static let ios181 = "com.apple.CoreSimulator.SimRuntime.iOS-18-1"
    private static let watch10 = "com.apple.CoreSimulator.SimRuntime.watchOS-10-0"

    private static let devicesJSON = """
    {
      "devices" : {
        "\(ios170)" : [
          { "udid" : "AAAAAAAA-0000-0000-0000-000000000001", "name" : "iPhone 14", "isAvailable" : false, "dataPathSize" : 1000 }
        ],
        "\(ios175)" : [
          { "udid" : "AAAAAAAA-0000-0000-0000-000000000002", "name" : "iPhone 15", "isAvailable" : true, "dataPathSize" : 2000 }
        ],
        "\(ios181)" : [
          { "udid" : "AAAAAAAA-0000-0000-0000-000000000003", "name" : "iPhone 16" }
        ]
      }
    }
    """

    private static func runtimeEntry(
        _ id: String, runtime: String, platform: String, version: String, deletable: Bool = true
    ) -> String {
        """
        "\(id)" : { "identifier" : "\(id)", "runtimeIdentifier" : "\(runtime)", "platformIdentifier" : "\(platform)",
          "version" : "\(version)", "path" : "/Library/Developer/CoreSimulator/Images/\(id).dmg",
          "sizeBytes" : 1000000, "deletable" : \(deletable) }
        """
    }

    private static let iphone = "com.apple.platform.iphonesimulator"
    private static let watch = "com.apple.platform.watchsimulator"

    private static let runtimesJSON = """
    {
      \(runtimeEntry("BBBBBBBB-0000-0000-0000-000000000170", runtime: ios170, platform: iphone, version: "17.0")),
      \(runtimeEntry("BBBBBBBB-0000-0000-0000-000000000172", runtime: ios172, platform: iphone, version: "17.2")),
      \(runtimeEntry("BBBBBBBB-0000-0000-0000-000000000175", runtime: ios175, platform: iphone, version: "17.5")),
      \(runtimeEntry("BBBBBBBB-0000-0000-0000-000000000181", runtime: ios181, platform: iphone, version: "18.1")),
      \(runtimeEntry("BBBBBBBB-0000-0000-0000-000000000100", runtime: watch10, platform: watch, version: "10.0")),
      "CCCCCCCC-0000-0000-0000-000000000001" : { "identifier" : "CCCCCCCC-0000-0000-0000-000000000001", "version" : "1.0" }
    }
    """

    @Test("Devices keep their runtime and availability; missing isAvailable means available")
    func parsesDevices() {
        let devices = SimulatorInventoryParser.devices(fromJSON: "warning: noise\n" + Self.devicesJSON)
            .sorted { $0.udid < $1.udid }

        #expect(devices.count == 3)
        #expect(devices[0].isAvailable == false)
        #expect(devices[0].runtimeIdentifier == Self.ios170)
        #expect(devices[0].dataPathSize == 1000)
        #expect(devices[1].isAvailable)
        #expect(devices[2].isAvailable)
        #expect(SimulatorInventoryParser.deviceDisplayName(devices[0]) == "iPhone 14 — iOS 17.0 (unavailable)")
        #expect(devices.filter { !$0.isAvailable }.map(\.name) == ["iPhone 14"])
    }

    @Test("Unreadable output gives no devices or runtimes")
    func unreadableOutput() {
        #expect(SimulatorInventoryParser.devices(fromJSON: "xcrun: error").isEmpty)
        #expect(SimulatorInventoryParser.runtimes(fromJSON: "").isEmpty)
    }

    @Test("Runtimes without a runtime identifier or path are dropped")
    func parsesRuntimes() {
        let runtimes = SimulatorInventoryParser.runtimes(fromJSON: Self.runtimesJSON)
        #expect(runtimes.count == 5)
        #expect(runtimes.allSatisfy { $0.isDeletable })
        #expect(runtimes.contains { $0.runtimeIdentifier == Self.ios172 && $0.version == "17.2" })
    }

    @Test("Only unused, deletable runtimes that are not the newest of their platform are offered")
    func removableRuntimes() {
        let runtimes = SimulatorInventoryParser.runtimes(fromJSON: Self.runtimesJSON)
        let devices = SimulatorInventoryParser.devices(fromJSON: Self.devicesJSON)

        let removable = SimulatorInventoryParser.removableRuntimes(runtimes, devices: devices)

        // 17.0: only an unavailable device uses it → offered. 17.2: unused → offered.
        // 17.5: an available device uses it. 18.1: newest iOS. watchOS 10.0: newest watchOS.
        #expect(Set(removable.map(\.runtimeIdentifier)) == [Self.ios170, Self.ios172])
    }

    @Test("Non-deletable runtimes are never offered")
    func nonDeletableRuntime() {
        let json = """
        {
          \(Self.runtimeEntry("BBBBBBBB-0000-0000-0000-000000000172", runtime: Self.ios172, platform: Self.iphone, version: "17.2", deletable: false)),
          \(Self.runtimeEntry("BBBBBBBB-0000-0000-0000-000000000181", runtime: Self.ios181, platform: Self.iphone, version: "18.1"))
        }
        """
        let runtimes = SimulatorInventoryParser.runtimes(fromJSON: json)
        #expect(SimulatorInventoryParser.removableRuntimes(runtimes, devices: []).isEmpty)
    }

    @Test("Runtime names and version ordering")
    func namesAndVersions() {
        #expect(SimulatorInventoryParser.runtimeName(Self.ios172) == "iOS 17.2")
        #expect(SimulatorInventoryParser.runtimeName("com.apple.CoreSimulator.SimRuntime.xrOS-2-0") == "visionOS 2.0")
        #expect(SimulatorInventoryParser.isOlder("17.9", than: "17.10"))
        #expect(!SimulatorInventoryParser.isOlder("18.0", than: "17.10"))
        #expect(SimulatorInventoryParser.isValidIdentifier("AAAAAAAA-0000-0000-0000-000000000001"))
        #expect(!SimulatorInventoryParser.isValidIdentifier("-rf"))
    }
}

// MARK: - Rust toolchains

@Suite("Rust toolchain parser")
struct RustToolchainParserTests {
    private static let list = """
    stable-aarch64-apple-darwin (active, default)
    nightly-aarch64-apple-darwin
    1.75.0-aarch64-apple-darwin
    beta-aarch64-apple-darwin
    """

    @Test("Default and active flags are read")
    func parsesFlags() {
        let toolchains = RustToolchainParser.toolchains(from: Self.list)
        #expect(toolchains.map(\.name) == [
            "stable-aarch64-apple-darwin", "nightly-aarch64-apple-darwin",
            "1.75.0-aarch64-apple-darwin", "beta-aarch64-apple-darwin",
        ])
        #expect(toolchains[0].isDefault && toolchains[0].isActive)
        #expect(!toolchains[1].isDefault && !toolchains[1].isActive)
    }

    @Test("Overrides are read; 'no overrides' gives none")
    func parsesOverrides() {
        let output = """
        /Users/someone/project-a    nightly
        /Users/someone/project-b    1.75.0-aarch64-apple-darwin
        """
        #expect(RustToolchainParser.overriddenToolchains(from: output) == ["nightly", "1.75.0-aarch64-apple-darwin"])
        #expect(RustToolchainParser.overriddenToolchains(from: "no overrides").isEmpty)
    }

    @Test("Default, active and overridden toolchains are kept")
    func removableSkipsProtected() {
        let toolchains = RustToolchainParser.toolchains(from: Self.list)
        let removable = RustToolchainParser.removable(toolchains, overrides: ["nightly", "1.75.0-aarch64-apple-darwin"])
        #expect(removable.map(\.name) == ["beta-aarch64-apple-darwin"])
    }

    @Test("A single toolchain is never offered")
    func singleToolchain() {
        let only = [RustToolchain(name: "nightly-aarch64-apple-darwin", isDefault: false, isActive: false)]
        #expect(RustToolchainParser.removable(only, overrides: []).isEmpty)
    }

    @Test("Names that could be options or paths are rejected")
    func validNames() {
        #expect(RustToolchainParser.isValidName("stable-aarch64-apple-darwin"))
        #expect(!RustToolchainParser.isValidName("-rf"))
        #expect(!RustToolchainParser.isValidName("../etc"))
        #expect(!RustToolchainParser.isValidName("info:"))
        #expect(RustToolchainParser.toolchains(from: "-bad (default)\n").isEmpty)
    }
}

// MARK: - Docker

@Suite("Docker disk usage parser")
struct DockerDiskUsageParserTests {
    private static let output = """
    {"Active":"3","Reclaimable":"8.211GB (35%)","Size":"23.4GB","TotalCount":"12","Type":"Images"}
    {"Active":"1","Reclaimable":"0B (0%)","Size":"12kB","TotalCount":"2","Type":"Containers"}
    {"Active":"2","Reclaimable":"1.5GB (50%)","Size":"3GB","TotalCount":"4","Type":"Local Volumes"}
    {"Active":"0","Reclaimable":"206.5MB","Size":"206.5MB","TotalCount":"30","Type":"Build Cache"}
    WARNING: not json
    """

    @Test("Reclaimable bytes per type use decimal units")
    func parsesRows() {
        let bytes = DockerDiskUsageParser.reclaimableBytes(from: Self.output)
        #expect(bytes["Images"] == 8_211_000_000)
        #expect(bytes["Containers"] == 0)
        #expect(bytes["Build Cache"] == 206_500_000)
        #expect(bytes.count == 4)
    }

    @Test("Human sizes")
    func humanSizes() {
        #expect(DockerDiskUsageParser.bytes(fromHumanSize: "1.2kB") == 1200)
        #expect(DockerDiskUsageParser.bytes(fromHumanSize: "0B") == 0)
        #expect(DockerDiskUsageParser.bytes(fromHumanSize: "8.211GB (35%)") == 8_211_000_000)
        #expect(DockerDiskUsageParser.bytes(fromHumanSize: "lots") == nil)
        #expect(DockerDiskUsageParser.bytes(fromHumanSize: "12XB") == nil)
    }

    @Test("Only unused images and build cache become items; volumes and containers never do")
    func itemsSkipVolumes() {
        let items = LiveDockerDataPrefetcher.items(from: DockerDiskUsageParser.reclaimableBytes(from: Self.output))
        #expect(items.map(\.url) == [DockerDataKind.unusedImages.url, DockerDataKind.buildCache.url])
        #expect(items.map(\.sizeInBytes) == [8_211_000_000, 206_500_000])
        #expect(items.allSatisfy { $0.category == .dockerData })

        let volumesOnly = LiveDockerDataPrefetcher.items(from: ["Local Volumes": 5_000_000_000, "Containers": 1])
        #expect(volumesOnly.isEmpty)
    }

    @Test("Kind is only recognized for exact Docker URLs in the Docker category")
    func kindOfItem() {
        let images = CleanupItem(url: DockerDataKind.unusedImages.url, category: .dockerData, displayName: "x", sizeInBytes: 1)
        let wrongCategory = CleanupItem(url: DockerDataKind.unusedImages.url, category: .userCaches, displayName: "x", sizeInBytes: 1)
        let volumes = CleanupItem(
            url: URL(string: "\(DockerDataKind.urlScheme):/docker/volumes")!, category: .dockerData, displayName: "x", sizeInBytes: 1
        )
        #expect(DockerDataKind.kind(of: images) == .unusedImages)
        #expect(DockerDataKind.kind(of: wrongCategory) == nil)
        #expect(DockerDataKind.kind(of: volumes) == nil)
    }
}

// MARK: - Local snapshots

@Suite("Local snapshot parser")
struct LocalSnapshotParserTests {
    @Test("Snapshot names are listed; header and malformed lines are skipped")
    func parsesNames() {
        let output = """
        Snapshots for disk /:
        com.apple.TimeMachine.2026-12-17-101500.local
          com.apple.TimeMachine.2026-12-18-083000.local
        com.apple.TimeMachine.2026-12-18-0830.local
        com.apple.TimeMachine.2026-12-18-08300a.local
        com.apple.os.update-ABCDEF.local
        """
        #expect(LocalSnapshotParser.snapshotNames(from: output) == [
            "com.apple.TimeMachine.2026-12-17-101500.local",
            "com.apple.TimeMachine.2026-12-18-083000.local",
        ])
    }

    @Test("Date part, display name and creation date")
    func dateParts() throws {
        let name = "com.apple.TimeMachine.2026-12-17-101500.local"
        #expect(LocalSnapshotParser.datePart(ofSnapshot: name) == "2026-12-17-101500")
        #expect(LocalSnapshotParser.displayName(forDate: "2026-12-17-101500") == "Snapshot 2026-12-17 10:15")

        let utc = try #require(TimeZone(identifier: "UTC"))
        let date = try #require(LocalSnapshotParser.creationDate(fromDate: "2026-12-17-101500", timeZone: utc))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        #expect([parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.second] == [2026, 12, 17, 10, 15, 0])
    }

    @Test("Date validation accepts only digits in YYYY-MM-DD-HHMMSS")
    func validDates() {
        #expect(LocalSnapshotParser.isValidDate("2026-12-17-101500"))
        #expect(!LocalSnapshotParser.isValidDate("2026-12-17"))
        #expect(!LocalSnapshotParser.isValidDate("2026-12-17-10150; rm"))
        #expect(!LocalSnapshotParser.isValidDate("-026-12-17-101500"))
    }

    @Test("Item date part requires the tmutil URL and category")
    func itemDatePart() throws {
        let name = "com.apple.TimeMachine.2026-12-17-101500.local"
        let url = try #require(LocalSnapshotParser.url(forSnapshot: name))
        let item = CleanupItem(url: url, category: .localSnapshots, displayName: "x", sizeInBytes: 0)
        let wrongCategory = CleanupItem(url: url, category: .userCaches, displayName: "x", sizeInBytes: 0)
        let fileItem = CleanupItem(
            url: URL(fileURLWithPath: "/\(name)"), category: .localSnapshots, displayName: "x", sizeInBytes: 0
        )
        #expect(LocalSnapshotParser.datePart(of: item) == "2026-12-17-101500")
        #expect(LocalSnapshotParser.datePart(of: wrongCategory) == nil)
        #expect(LocalSnapshotParser.datePart(of: fileItem) == nil)
    }
}
