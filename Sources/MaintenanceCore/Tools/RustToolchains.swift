import Foundation
import os

/// One line of `rustup toolchain list`.
public struct RustToolchain: Sendable, Equatable {
    public let name: String
    public let isDefault: Bool
    public let isActive: Bool
}

/// Pure parsing and selection for Rust toolchain cleanup.
public enum RustToolchainParser {
    /// Parses lines such as `stable-aarch64-apple-darwin (active, default)` or `nightly-… (default)`.
    public static func toolchains(from output: String) -> [RustToolchain] {
        output.split(whereSeparator: \.isNewline).compactMap { rawLine in
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let name = line.split(separator: " ").first.map(String.init), isValidName(name) else { return nil }
            let flags = line.dropFirst(name.count).lowercased()
            return RustToolchain(name: name, isDefault: flags.contains("default"), isActive: flags.contains("active"))
        }
    }

    /// Toolchains named by `rustup override list` (`<path>  <toolchain>` per line, or `no overrides`).
    public static func overriddenToolchains(from output: String) -> Set<String> {
        Set(output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 2, line.lowercased() != "no overrides",
                  let name = fields.last, isValidName(name) else { return nil }
            return name
        })
    }

    /// Every toolchain except the default, the active one and overridden ones; nothing when only one exists.
    public static func removable(_ toolchains: [RustToolchain], overrides: Set<String>) -> [RustToolchain] {
        guard toolchains.count > 1 else { return [] }
        return toolchains.filter { toolchain in
            !toolchain.isDefault && !toolchain.isActive
                && !overrides.contains { isCovered(toolchain.name, byOverride: $0) }
        }
    }

    /// An override may name the toolchain fully or without its host triple (`nightly`, `1.75`).
    static func isCovered(_ name: String, byOverride override: String) -> Bool {
        name == override || name.hasPrefix(override + "-")
    }

    /// Letters, digits, `.`, `_`, `-`; never starting with `-` and never `..` (it is also a folder name).
    public static func isValidName(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first, first != "-", !name.contains(".."), name.count <= 200 else {
            return false
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        return name.unicodeScalars.allSatisfy { $0.isASCII && allowed.contains($0) }
    }
}

/// Where `rustup` and its toolchains live for the current user.
struct RustupEnvironment: Sendable {
    let home: URL

    var toolchainsFolder: URL { home.appendingPathComponent(".rustup/toolchains", isDirectory: true).standardizedFileURL }

    var rustupCandidates: [String] {
        [home.appendingPathComponent(".cargo/bin/rustup").path, "/opt/homebrew/bin/rustup", "/usr/local/bin/rustup"]
    }

    func command(runner: any HomebrewCommandRunning) -> ToolCommand? {
        ToolLocator.firstExecutable(rustupCandidates).map {
            ToolCommand(toolName: "rustup", executable: $0, runner: runner)
        }
    }
}

/// Lists Rust toolchains other than the default, active and overridden ones.
public struct LiveRustToolchainPrefetcher: CleanupPrefetching {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "RustToolchainPrefetcher")
    public static let defaultTimeout: Duration = .seconds(30)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration
    private let environment: RustupEnvironment

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = LiveRustToolchainPrefetcher.defaultTimeout,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.runner = runner
        self.timeout = timeout
        self.environment = RustupEnvironment(home: home)
    }

    public func items() async throws -> [CleanupItem] {
        guard let rustup = environment.command(runner: runner) else {
            Self.logger.notice("rustup not found; skipping Rust toolchains")
            return []
        }
        let path = ToolCommand.extraSearchPaths
        let list = try await rustup.runChecked(["toolchain", "list"], timeout: timeout, searchPath: path)
        let overrides = try await rustup.runChecked(["override", "list"], timeout: timeout, searchPath: path)
        let removable = RustToolchainParser.removable(
            RustToolchainParser.toolchains(from: list),
            overrides: RustToolchainParser.overriddenToolchains(from: overrides)
        )
        let items = try await Self.makeItems(removable, folder: environment.toolchainsFolder)
        Self.logger.info("Rust: \(items.count) removable toolchains")
        return items
    }

    @concurrent
    private static func makeItems(_ toolchains: [RustToolchain], folder: URL) async throws -> [CleanupItem] {
        let inspector = CleanupFileInspector(fileManager: .default)
        return try toolchains.compactMap { toolchain in
            try Task.checkCancellation()
            let url = folder.appendingPathComponent(toolchain.name, isDirectory: true)
            let size = (try? inspector.allocatedSize(of: url)) ?? 0
            guard size > 0 else { return nil }
            return CleanupItem(
                url: url, category: .rustToolchains, displayName: toolchain.name, sizeInBytes: size,
                lastAccessed: inspector.lastAccessDate(of: url), lastModified: inspector.modificationDate(of: url)
            )
        }
    }
}

/// Removes toolchains with `rustup toolchain uninstall <name>`. Permanent: nothing goes to the Trash.
public struct RustToolchainCleaner: CleanupPerforming {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "RustToolchainCleaner")
    public static let defaultTimeout: Duration = .seconds(180)

    private let runner: any HomebrewCommandRunning
    private let timeout: Duration
    private let environment: RustupEnvironment

    public init(
        runner: any HomebrewCommandRunning = HomebrewProcessRunner(),
        timeout: Duration = RustToolchainCleaner.defaultTimeout,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.runner = runner
        self.timeout = timeout
        self.environment = RustupEnvironment(home: home)
    }

    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items) { _, _ in }
    }

    public func clean(
        _ items: [CleanupItem], progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        let rustup = environment.command(runner: runner)
        return await ToolCleanupLoop.run(items, logger: Self.logger, progress: progress) { item in
            guard let rustup else { throw ToolCleanupError.notInstalled(tool: "rustup") }
            let name = try toolchainName(of: item)
            _ = try await rustup.runChecked(
                ["toolchain", "uninstall", name], timeout: timeout, searchPath: ToolCommand.extraSearchPaths
            )
        }
    }

    /// The toolchain name, only for an item that is exactly `~/.rustup/toolchains/<name>`.
    func toolchainName(of item: CleanupItem) throws -> String {
        let folder = item.url.standardizedFileURL
        let name = folder.lastPathComponent
        guard item.category == .rustToolchains, item.url.isFileURL,
              folder.deletingLastPathComponent().standardizedFileURL.path == environment.toolchainsFolder.path,
              RustToolchainParser.isValidName(name) else {
            throw ToolCleanupError.invalidItem(item.displayName)
        }
        return name
    }
}
