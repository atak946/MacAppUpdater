import Foundation
import os

/// The two Docker items App Updater offers. They have no file of their own, so their URLs use a
/// private, non-file scheme (the UI hides "Show in Finder" for non-file URLs). Volumes and
/// containers are never offered.
public enum DockerDataKind: String, Sendable, CaseIterable {
    case unusedImages = "images"
    case buildCache = "build-cache"

    public static let urlScheme = "x-macappupdater-docker"

    public var url: URL { URL(string: "\(Self.urlScheme):/docker/\(rawValue)")! }

    /// `docker system df` row type this item reclaims.
    var dfType: String {
        switch self {
        case .unusedImages: "Images"
        case .buildCache: "Build Cache"
        }
    }

    public var displayName: String {
        switch self {
        case .unusedImages: "Unused images"
        case .buildCache: "Build cache"
        }
    }

    /// Prune arguments; `-f` skips the interactive confirmation, `-a` includes every unused image/cache entry.
    var pruneArguments: [String] {
        switch self {
        case .unusedImages: ["image", "prune", "-a", "-f"]
        case .buildCache: ["builder", "prune", "-a", "-f"]
        }
    }

    /// The kind an item stands for, only when its URL is exactly one of the two Docker URLs.
    public static func kind(of item: CleanupItem) -> DockerDataKind? {
        guard item.category == .dockerData else { return nil }
        return allCases.first { $0.url == item.url }
    }
}

/// Pure parsing of `docker system df --format '{{json .}}'` (one JSON object per line).
public enum DockerDiskUsageParser {
    private struct Row: Decodable {
        let type: String
        let reclaimable: String
        enum CodingKeys: String, CodingKey {
            case type = "Type"
            case reclaimable = "Reclaimable"
        }
    }

    /// Reclaimable bytes per row type (`Images`, `Build Cache`, ...); lines that are not JSON are skipped.
    public static func reclaimableBytes(from output: String) -> [String: Int64] {
        output.split(whereSeparator: \.isNewline).reduce(into: [String: Int64]()) { result, line in
            guard let row = try? JSONDecoder().decode(Row.self, from: Data(line.utf8)),
                  let bytes = bytes(fromHumanSize: row.reclaimable) else { return }
            result[row.type] = bytes
        }
    }

    /// Parses Docker's decimal sizes such as `8.211GB (35%)`, `206.5MB`, `1.2kB`, `0B`.
    public static func bytes(fromHumanSize text: String) -> Int64? {
        let token = text.split(separator: " ").first.map(String.init) ?? ""
        guard let unitStart = token.firstIndex(where: { $0.isLetter }),
              let value = Double(token[..<unitStart]), value >= 0 else { return nil }
        let multipliers: [String: Double] = [
            "b": 1, "kb": 1e3, "mb": 1e6, "gb": 1e9, "tb": 1e12, "pb": 1e15,
        ]
        guard let multiplier = multipliers[token[unitStart...].lowercased()] else { return nil }
        return Int64((value * multiplier).rounded())
    }
}

/// Where the `docker` CLI lives (Docker Desktop, OrbStack, Colima, Rancher Desktop, Homebrew).
struct DockerEnvironment: Sendable {
    let home: URL

    var candidates: [String] {
        [
            "/usr/local/bin/docker", "/opt/homebrew/bin/docker",
            "/Applications/Docker.app/Contents/Resources/bin/docker",
            home.appendingPathComponent(".docker/bin/docker").path,
            home.appendingPathComponent(".orbstack/bin/docker").path,
            home.appendingPathComponent(".rd/bin/docker").path,
        ]
    }

    func command(runner: any HomebrewCommandRunning) -> ToolCommand? {
        ToolLocator.firstExecutable(candidates).map { ToolCommand(toolName: "docker", executable: $0, runner: runner) }
    }
}

/// Offers Docker's unused images and build cache, only when the CLI exists and the daemon answers quickly.
public struct LiveDockerDataPrefetcher: CleanupPrefetching {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "DockerDataPrefetcher")
    /// A stopped Docker Desktop makes the CLI hang; never hold up a scan for it.
    public static let daemonTimeout: Duration = .seconds(5)
    public static let defaultTimeout: Duration = .seconds(60)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration
    private let environment: DockerEnvironment

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = LiveDockerDataPrefetcher.defaultTimeout,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.runner = runner
        self.timeout = timeout
        self.environment = DockerEnvironment(home: home)
    }

    public func items() async throws -> [CleanupItem] {
        guard let docker = environment.command(runner: runner) else {
            Self.logger.notice("docker CLI not found; skipping Docker data")
            return []
        }
        let path = ToolCommand.extraSearchPaths
        do {
            _ = try await docker.runChecked(
                ["version", "--format", "{{.Server.Version}}"], timeout: Self.daemonTimeout, searchPath: path
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Self.logger.notice("Docker daemon not answering: \(error.localizedDescription, privacy: .public)")
            return []
        }
        let output = try await docker.runChecked(
            ["system", "df", "--format", "{{json .}}"], timeout: timeout, searchPath: path
        )
        let items = Self.items(from: DockerDiskUsageParser.reclaimableBytes(from: output))
        Self.logger.info("Docker: \(items.count) reclaimable items")
        return items
    }

    static func items(from reclaimable: [String: Int64]) -> [CleanupItem] {
        DockerDataKind.allCases.compactMap { kind in
            guard let bytes = reclaimable[kind.dfType], bytes > 0 else { return nil }
            return CleanupItem(url: kind.url, category: .dockerData, displayName: kind.displayName, sizeInBytes: bytes)
        }
    }
}

/// Runs `docker image prune -a -f` / `docker builder prune -a -f`. Never touches volumes or containers.
public struct DockerDataCleaner: CleanupPerforming {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "DockerDataCleaner")
    public static let defaultTimeout: Duration = .seconds(600)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration
    private let environment: DockerEnvironment

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = DockerDataCleaner.defaultTimeout,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.runner = runner
        self.timeout = timeout
        self.environment = DockerEnvironment(home: home)
    }

    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    public func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        let docker = environment.command(runner: runner)
        return await ToolCleanupLoop.run(items, logger: Self.logger, progress: progress) { item in
            guard let kind = DockerDataKind.kind(of: item) else { throw ToolCleanupError.invalidItem(item.displayName) }
            guard let docker else { throw ToolCleanupError.notInstalled(tool: "docker") }
            _ = try await docker.runChecked(kind.pruneArguments, timeout: timeout, searchPath: ToolCommand.extraSearchPaths)
        }
    }
}
