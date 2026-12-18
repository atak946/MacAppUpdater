import Foundation
import Testing
@testable import MaintenanceCore

/// A `UserDefaults` suite private to one test, removed on deinit.
private final class ThrowawayDefaults {
    let suiteName: String
    let defaults: UserDefaults

    struct Unavailable: Error {}

    init() throws {
        let name = "MaintenanceCoreTests-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else { throw Unavailable() }
        self.suiteName = name
        self.defaults = defaults
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

// MARK: - Exclusions

@Suite("Cleanup exclusions")
struct CleanupExclusionsTests {
    private static let root = "/Users/maintenance-core-tests"

    private func url(_ relative: String) -> URL {
        URL(fileURLWithPath: "\(Self.root)/\(relative)")
    }

    private func item(_ relative: String, _ category: CleanupCategory) -> CleanupItem {
        CleanupItem(url: url(relative), category: category, displayName: relative, sizeInBytes: 1)
    }

    @Test("an excluded path and everything inside it are contained; siblings with the same prefix are not")
    func containsExactAndChildPaths() {
        let exclusions = CleanupExclusions().adding(url("Projects/app"))

        #expect(exclusions.contains(url("Projects/app")))
        #expect(exclusions.contains(url("Projects/app/node_modules")))
        #expect(!exclusions.contains(url("Projects/app2")))
        #expect(!exclusions.contains(url("Projects")))
    }

    @Test("contains(path:) matches exact and child paths")
    func containsPath() {
        let exclusions = CleanupExclusions(paths: ["/a/b"])

        #expect(exclusions.contains(path: "/a/b"))
        #expect(exclusions.contains(path: "/a/b/c"))
        #expect(!exclusions.contains(path: "/a/bc"))
    }

    @Test("adding is idempotent and sorted; removing drops only that path; empty paths are ignored")
    func addingAndRemoving() {
        let first = url("B").cleanupCanonicalPath
        let second = url("A").cleanupCanonicalPath
        let exclusions = CleanupExclusions(paths: [""])
            .adding(url("B"))
            .adding(url("A"))
            .adding(url("B"))

        #expect(exclusions.paths == [second, first])
        #expect(exclusions.removing(first).paths == [second])
        #expect(exclusions.removing(first).removing(second).isEmpty)
        #expect(CleanupExclusions(paths: [""]).isEmpty)
    }

    @Test("filtering a report drops excluded items and groups left empty, keeping order")
    func filteringReport() {
        let scannedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let report = CleanupScanReport(groups: [
            CleanupGroup(category: .projectArtifacts, items: [
                item("Projects/app/node_modules", .projectArtifacts),
                item("Projects/kept/node_modules", .projectArtifacts),
            ]),
            CleanupGroup(category: .aiModels, items: [item("Models/llama", .aiModels)]),
            CleanupGroup(category: .logs, items: [item("Logs/app.log", .logs)]),
        ], scannedAt: scannedAt)
        let exclusions = CleanupExclusions()
            .adding(url("Projects/app"))
            .adding(url("Models"))

        let filtered = exclusions.filtering(report)

        #expect(filtered.groups.map(\.category) == [.projectArtifacts, .logs])
        #expect(filtered.groups.first?.items.map(\.displayName) == ["Projects/kept/node_modules"])
        #expect(filtered.scannedAt == scannedAt)
        #expect(CleanupExclusions().filtering(report) == report)
    }

    @Test("the store persists additions and removals across instances over the same defaults")
    func storeRoundTrip() throws {
        let suite = try ThrowawayDefaults()
        let store = CleanupExclusionStore(defaults: suite.defaults)
        let excluded = url("Projects/app")

        store.add(excluded)
        let other = CleanupExclusionStore(defaults: suite.defaults)

        #expect(other.paths == [excluded.cleanupCanonicalPath])
        #expect(other.isExcluded(url("Projects/app/node_modules")))

        other.remove(excluded.cleanupCanonicalPath)
        #expect(store.paths.isEmpty)

        store.add(excluded)
        store.removeAll()
        #expect(other.exclusions.isEmpty)
    }
}

// MARK: - Thresholds

@Suite("Cleanup threshold store")
struct CleanupThresholdStoreTests {
    private static let megabyte = CleanupScanConfiguration.megabyte
    private static let day = CleanupScanConfiguration.day

    @Test("with nothing stored, the configuration uses the defaults")
    func defaults() throws {
        let suite = try ThrowawayDefaults()
        let configuration = CleanupThresholdStore(defaults: suite.defaults).configuration()

        #expect(configuration.largeFileMinimumSize == Int64(CleanupThresholds.defaultLargeFileMinimumSizeMB) * Self.megabyte)
        #expect(configuration.largeFileMinimumIdleAge == TimeInterval(CleanupThresholds.defaultLargeFileIdleDays) * Self.day)
        #expect(configuration.installerMinimumAge == TimeInterval(CleanupThresholds.defaultInstallerAgeDays) * Self.day)
        #expect(configuration.projectArtifactMinimumIdleAge
            == TimeInterval(CleanupThresholds.defaultProjectIdleDays) * Self.day)
        #expect(configuration == CleanupScanConfiguration())
    }

    @Test("stored choices map onto the scan configuration; other values come from base")
    func storedValues() throws {
        let suite = try ThrowawayDefaults()
        suite.defaults.set(1_024, forKey: CleanupThresholds.largeFileMinimumSizeKey)
        suite.defaults.set(90, forKey: CleanupThresholds.largeFileIdleDaysKey)
        suite.defaults.set(7, forKey: CleanupThresholds.installerAgeDaysKey)
        suite.defaults.set(14, forKey: CleanupThresholds.projectIdleDaysKey)
        let base = CleanupScanConfiguration(minimumCacheSize: 42, projectArtifactMaximumDepth: 3)

        let configuration = CleanupThresholdStore(defaults: suite.defaults, base: base).configuration()

        #expect(configuration.largeFileMinimumSize == 1_024 * Self.megabyte)
        #expect(configuration.largeFileMinimumIdleAge == 90 * Self.day)
        #expect(configuration.installerMinimumAge == 7 * Self.day)
        #expect(configuration.projectArtifactMinimumIdleAge == 14 * Self.day)
        #expect(configuration.minimumCacheSize == 42)
        #expect(configuration.projectArtifactMaximumDepth == 3)
    }

    @Test("values outside the choices fall back to the defaults")
    func invalidValuesFallBack() throws {
        let suite = try ThrowawayDefaults()
        suite.defaults.set(123, forKey: CleanupThresholds.largeFileMinimumSizeKey)
        suite.defaults.set(-5, forKey: CleanupThresholds.largeFileIdleDaysKey)
        suite.defaults.set("soon", forKey: CleanupThresholds.installerAgeDaysKey)
        suite.defaults.set(0, forKey: CleanupThresholds.projectIdleDaysKey)

        let configuration = CleanupThresholdStore(defaults: suite.defaults).configuration()

        #expect(configuration == CleanupScanConfiguration())
    }

    @Test("validated keeps a listed choice and replaces anything else")
    func validated() {
        #expect(CleanupThresholds.validated(90, in: [30, 90], fallback: 30) == 90)
        #expect(CleanupThresholds.validated(45, in: [30, 90], fallback: 30) == 30)
    }

    @Test("restoreDefaults removes every stored choice")
    func restoreDefaults() throws {
        let suite = try ThrowawayDefaults()
        suite.defaults.set(5_120, forKey: CleanupThresholds.largeFileMinimumSizeKey)
        suite.defaults.set(7, forKey: CleanupThresholds.projectIdleDaysKey)
        let store = CleanupThresholdStore(defaults: suite.defaults)

        store.restoreDefaults()

        #expect(CleanupThresholds.allKeys.allSatisfy { suite.defaults.object(forKey: $0) == nil })
        #expect(store.configuration() == CleanupScanConfiguration())
    }
}
