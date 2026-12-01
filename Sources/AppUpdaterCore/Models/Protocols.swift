import Foundation

/// Abstraction over HTTP so sources and downloader are testable.
public protocol HTTPClient: Sendable {
    func data(from url: URL) async throws -> Data
}

/// Abstraction over running command-line tools (hdiutil, codesign, ditto, ...).
public protocol CommandRunner: Sendable {
    @discardableResult
    func run(_ executable: String, arguments: [String]) async throws -> String

    /// Like `run`, but hands each output line to `onLine` as the tool prints it.
    @discardableResult
    func run(
        _ executable: String, arguments: [String], onLine: @escaping @Sendable (String) -> Void
    ) async throws -> String
}

extension CommandRunner {
    /// Runners that cannot stream report every line once the tool has finished.
    @discardableResult
    public func run(
        _ executable: String, arguments: [String], onLine: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        let output = try await run(executable, arguments: arguments)
        output.split(whereSeparator: \.isNewline).forEach { onLine(String($0)) }
        return output
    }
}

public protocol AppScanning: Sendable {
    func scan() async throws -> [InstalledApp]
}

/// A provider that knows how to find updates for some subset of apps.
public protocol UpdateSource: Sendable {
    var kind: UpdateSourceKind { get }
    /// Whether this source is applicable to the given app.
    func canHandle(_ app: InstalledApp) -> Bool
    /// Returns an update if a newer version exists, otherwise nil.
    func checkForUpdate(_ app: InstalledApp) async throws -> AvailableUpdate?
}

public protocol VersionComparing: Sendable {
    /// Returns true when `candidate` is newer than `current`.
    func isNewer(_ candidate: String, than current: String) -> Bool
}

public protocol UpdateDownloading: Sendable {
    /// Downloads and verifies integrity (checksum when provided). Returns local file URL.
    func download(_ update: AvailableUpdate) async throws -> URL
}

public protocol SignatureVerifying: Sendable {
    /// Returns Team Identifier of a signed bundle, throws if signature is invalid.
    func teamIdentifier(of bundleURL: URL) async throws -> String
    /// Apple-anchored team of a signed bundle without hashing its resources. It names the
    /// publisher (for display, or for the team an update must be signed by), but never proves
    /// the bundle's contents are intact, so never use it to trust a bundle you are about to run.
    func signingTeam(of bundleURL: URL) async throws -> String
    /// Whether the bundle is Apple's own platform code (Safari and other system apps), which is
    /// signed by Apple without a Team ID. For display only, like `signingTeam(of:)`.
    func isApplePlatformCode(_ bundleURL: URL) async -> Bool
}

public extension SignatureVerifying {
    func signingTeam(of bundleURL: URL) async throws -> String {
        try await teamIdentifier(of: bundleURL)
    }

    func isApplePlatformCode(_ bundleURL: URL) async -> Bool { false }
}

public protocol UpdateInstalling: Sendable {
    /// Installs the downloaded package, replacing `update.app`.
    func install(_ update: AvailableUpdate, from packageURL: URL) async throws
}
