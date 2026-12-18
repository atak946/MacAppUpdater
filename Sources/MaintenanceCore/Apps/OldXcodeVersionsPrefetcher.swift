import AppUpdaterCore
import Foundation
import os

/// Lists Xcode copies in `/Applications` and `~/Applications` other than the one `xcode-select`
/// points to. When no Xcode is selected (command failed, or Command Line Tools are selected),
/// `/Applications/Xcode.app` is kept and only the other copies are listed.
public struct OldXcodeVersionsPrefetcher: CleanupPrefetching {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "OldXcodeVersionsPrefetcher")

    private let locations: AppBundleLocations
    private let activeXcode: @Sendable () async -> URL?
    private let reader = BundleInfoReader()

    public init(
        locations: AppBundleLocations = AppBundleLocations(),
        activeXcode: @escaping @Sendable () async -> URL? = { await XcodeSelection.activeXcodeApp() }
    ) {
        self.locations = locations
        self.activeXcode = activeXcode
    }

    public func items() async throws -> [CleanupItem] {
        let kept = XcodeSelection.keptXcode(active: await activeXcode())
        var found: [CleanupItem] = []
        for url in locations.candidateAppBundles() {
            try Task.checkCancellation()
            guard !XcodeSelection.isSameBundle(url, kept),
                  let app = try? reader.read(appAt: url),
                  app.bundleIdentifier == XcodeSelection.bundleIdentifier
            else { continue }
            found.append(await item(for: app))
        }
        Self.logger.info("Old Xcode versions: \(found.count) besides the selected one")
        return found.sorted { $0.sizeInBytes > $1.sizeInBytes }
    }

    private func item(for app: InstalledApp) async -> CleanupItem {
        let url = app.url.standardizedFileURL
        let size = await Task.detached(priority: .utility) { AppBundleLocations.allocatedSize(of: url) }.value
        return CleanupItem(
            url: url,
            category: .oldXcodeVersions,
            displayName: "Xcode \(app.shortVersion) (\(url.lastPathComponent))",
            sizeInBytes: size,
            lastAccessed: AppBundleLocations.spotlightLastUsedDate(of: url),
            ownerBundleIdentifier: app.bundleIdentifier
        )
    }
}

/// The Xcode chosen with `xcode-select`.
public enum XcodeSelection {
    public static let bundleIdentifier = "com.apple.dt.Xcode"
    /// Kept when no Xcode is selected.
    public static let defaultXcode = URL(fileURLWithPath: "/Applications/Xcode.app", isDirectory: true)

    private static let logger = Logger(subsystem: "com.macappupdater", category: "XcodeSelection")
    private static let xcodeSelect = URL(fileURLWithPath: "/usr/bin/xcode-select")

    /// The `.app` containing the developer directory `xcode-select -p` prints, or nil when the
    /// command fails or Command Line Tools are selected.
    public static func activeXcodeApp() async -> URL? {
        await Task.detached(priority: .utility) { developerDirectory().flatMap(xcodeApp(containing:)) }.value
    }

    /// The bundle that must never be offered: the active Xcode, or `/Applications/Xcode.app` if none.
    static func keptXcode(active: URL?) -> URL {
        active ?? defaultXcode
    }

    static func isSameBundle(_ lhs: URL, _ rhs: URL) -> Bool {
        lhs.resolvingSymlinksInPath().standardizedFileURL.path == rhs.resolvingSymlinksInPath().standardizedFileURL.path
    }

    static func xcodeApp(containing developerDirectory: URL) -> URL? {
        let resolved = developerDirectory.resolvingSymlinksInPath().standardizedFileURL
        guard resolved.lastPathComponent == "Developer",
              resolved.deletingLastPathComponent().lastPathComponent == "Contents"
        else { return nil }
        let app = resolved.deletingLastPathComponent().deletingLastPathComponent()
        return app.pathExtension.lowercased() == "app" ? app : nil
    }

    private static func developerDirectory() -> URL? {
        let process = Process()
        let output = Pipe()
        process.executableURL = xcodeSelect
        process.arguments = ["-p"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            logger.notice("xcode-select could not start: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        // Poll instead of `waitUntilExit()`, which can miss the exit on a worker thread and block forever.
        let deadline = Date().addingTimeInterval(5)
        while process.isRunning, Date() < deadline { usleep(10_000) }
        guard !process.isRunning else {
            process.terminate()
            logger.notice("xcode-select -p did not exit in time")
            return nil
        }
        guard process.terminationStatus == 0 else {
            logger.notice("xcode-select -p exited with \(process.terminationStatus)")
            return nil
        }
        let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : URL(fileURLWithPath: path, isDirectory: true)
    }
}
