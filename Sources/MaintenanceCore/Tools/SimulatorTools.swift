import Foundation
import os

/// Where `simctl` keeps per-device data, and how to reach `xcrun`.
struct SimulatorEnvironment: Sendable {
    static let xcrun = "/usr/bin/xcrun"
    static let xcodeSelect = "/usr/bin/xcode-select"

    let home: URL

    var devicesFolder: URL {
        home.appendingPathComponent("Library/Developer/CoreSimulator/Devices", isDirectory: true).standardizedFileURL
    }

    func deviceFolder(udid: String) -> URL {
        devicesFolder.appendingPathComponent(udid, isDirectory: true)
    }

    /// Developer tools are selected (never triggers the Command Line Tools install prompt, unlike a bare `xcrun`).
    static func hasDeveloperTools(runner: any HomebrewCommandRunning) async -> Bool {
        let command = ToolCommand(toolName: "xcode-select", executable: xcodeSelect, runner: runner)
        return (try? await command.runChecked(["-p"], timeout: .seconds(10))) != nil
    }
}

/// Lists unavailable simulator devices and unused, superseded simulator runtimes via `xcrun simctl`.
public struct LiveSimulatorPrefetcher: CleanupPrefetching {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "SimulatorPrefetcher")
    public static let defaultTimeout: Duration = .seconds(60)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration
    private let environment: SimulatorEnvironment

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = LiveSimulatorPrefetcher.defaultTimeout,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.runner = runner
        self.timeout = timeout
        self.environment = SimulatorEnvironment(home: home)
    }

    public func items() async throws -> [CleanupItem] {
        guard FileManager.default.fileExists(atPath: environment.devicesFolder.path),
              await SimulatorEnvironment.hasDeveloperTools(runner: runner) else {
            Self.logger.notice("No simulators or developer tools; skipping simulators")
            return []
        }
        let simctl = ToolCommand(toolName: "simctl", executable: SimulatorEnvironment.xcrun, runner: runner)
        let devices = SimulatorInventoryParser.devices(
            fromJSON: try await simctl.runChecked(["simctl", "list", "--json", "devices"], timeout: timeout)
        )
        let runtimes = await Self.runtimeImages(simctl: simctl, timeout: timeout)
        let removable = SimulatorInventoryParser.removableRuntimes(runtimes, devices: devices)
        let unavailable = devices.filter { !$0.isAvailable && SimulatorInventoryParser.isValidIdentifier($0.udid) }
        let items = try await Self.makeItems(devices: unavailable, runtimes: removable, environment: environment)
        Self.logger.info("Simulators: \(unavailable.count) unavailable devices, \(removable.count) old runtimes")
        return items
    }

    /// Runtime images; an Xcode without `simctl runtime` (before 14) simply has none to offer.
    static func runtimeImages(simctl: ToolCommand, timeout: Duration) async -> [SimulatorRuntimeImage] {
        do {
            return SimulatorInventoryParser.runtimes(
                fromJSON: try await simctl.runChecked(["simctl", "runtime", "list", "-j"], timeout: timeout)
            )
        } catch {
            logger.notice("simctl runtime list unavailable: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// Measures folders off the caller's actor.
    @concurrent
    private static func makeItems(
        devices: [SimulatorDevice], runtimes: [SimulatorRuntimeImage], environment: SimulatorEnvironment
    ) async throws -> [CleanupItem] {
        let inspector = CleanupFileInspector(fileManager: .default)
        let deviceItems = try devices.compactMap { device -> CleanupItem? in
            try Task.checkCancellation()
            let folder = environment.deviceFolder(udid: device.udid)
            return item(url: folder, name: SimulatorInventoryParser.deviceDisplayName(device),
                        reported: device.dataPathSize, inspector: inspector)
        }
        let runtimeItems = try runtimes.compactMap { image -> CleanupItem? in
            try Task.checkCancellation()
            let name = SimulatorInventoryParser.runtimeName(image.runtimeIdentifier) + " runtime"
            return item(url: URL(fileURLWithPath: image.path), name: name, reported: image.sizeBytes, inspector: inspector)
        }
        return deviceItems + runtimeItems
    }

    /// Allocated size when readable, else the size `simctl` reported; nil when neither is positive.
    private static func item(url: URL, name: String, reported: Int64?, inspector: CleanupFileInspector) -> CleanupItem? {
        let measured = (try? inspector.allocatedSize(of: url)) ?? 0
        let size = measured > 0 ? measured : (reported ?? 0)
        guard size > 0 else { return nil }
        return CleanupItem(
            url: url, category: .simulators, displayName: name, sizeInBytes: size,
            lastModified: inspector.modificationDate(of: url)
        )
    }
}

/// Deletes unavailable devices with `xcrun simctl delete <UDID>` and runtimes with
/// `xcrun simctl runtime delete <image UUID>`. Permanent: nothing goes to the Trash.
public struct SimulatorCleaner: CleanupPerforming {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "SimulatorCleaner")
    public static let defaultTimeout: Duration = .seconds(300)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration
    private let environment: SimulatorEnvironment

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = SimulatorCleaner.defaultTimeout,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.runner = runner
        self.timeout = timeout
        self.environment = SimulatorEnvironment(home: home)
    }

    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    public func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        let simctl = ToolCommand(toolName: "simctl", executable: SimulatorEnvironment.xcrun, runner: runner)
        let needsRuntimes = items.contains { deviceUDID(of: $0) == nil }
        let runtimes = needsRuntimes ? await LiveSimulatorPrefetcher.runtimeImages(simctl: simctl, timeout: .seconds(60)) : []
        return await ToolCleanupLoop.run(items, logger: Self.logger, progress: progress) { item in
            let arguments = try Self.arguments(for: item, udid: deviceUDID(of: item), runtimes: runtimes)
            _ = try await simctl.runChecked(arguments, timeout: timeout)
        }
    }

    /// The UDID of an item that is exactly `~/Library/Developer/CoreSimulator/Devices/<UDID>`.
    func deviceUDID(of item: CleanupItem) -> String? {
        guard item.url.isFileURL else { return nil }
        let folder = item.url.standardizedFileURL
        let udid = folder.lastPathComponent
        guard folder.deletingLastPathComponent().standardizedFileURL.path == environment.devicesFolder.path,
              SimulatorInventoryParser.isValidIdentifier(udid) else { return nil }
        return udid
    }

    /// `simctl` arguments for a validated item; runtimes are matched by path against a fresh listing.
    static func arguments(for item: CleanupItem, udid: String?, runtimes: [SimulatorRuntimeImage]) throws -> [String] {
        guard item.category == .simulators, item.url.isFileURL else {
            throw ToolCleanupError.invalidItem(item.displayName)
        }
        if let udid { return ["simctl", "delete", udid] }
        let path = item.url.standardizedFileURL.path
        guard let image = runtimes.first(where: { URL(fileURLWithPath: $0.path).standardizedFileURL.path == path }),
              image.isDeletable, SimulatorInventoryParser.isValidIdentifier(image.identifier) else {
            throw ToolCleanupError.invalidItem(item.displayName)
        }
        return ["simctl", "runtime", "delete", image.identifier]
    }
}
