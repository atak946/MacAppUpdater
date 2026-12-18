import AppKit
import Foundation
import os

/// Who signed the bundle and whether other bundles claim its identifier.
/// A bundle ID is just an Info.plist string, so a planted look-alike can claim another app's ID.
public struct BundleIntegrity: Sendable, Hashable {
    /// Team ID from a valid code signature; nil when unsigned, ad-hoc signed or invalid.
    public let teamIdentifier: String?
    /// Why the signature could not be validated; nil when it is valid.
    public let signatureProblem: String?
    /// Other bundles on disk with the same bundle identifier.
    public let duplicateBundles: [URL]

    public init(teamIdentifier: String?, signatureProblem: String?, duplicateBundles: [URL]) {
        self.teamIdentifier = teamIdentifier
        self.signatureProblem = signatureProblem
        self.duplicateBundles = duplicateBundles
    }

    /// Not checked (e.g. plans built in tests or by callers without a verifier).
    public static let unverified = BundleIntegrity(teamIdentifier: nil, signatureProblem: nil, duplicateBundles: [])

    public var hasDuplicates: Bool { !duplicateBundles.isEmpty }
}

/// Result of the dry-run scan: the app bundle plus leftovers. Nothing has been touched yet.
public struct UninstallPlan: Sendable, Hashable {
    public let app: InstalledApp
    /// The `.app` bundle itself (kind `.appBundle`, confidence `.exact`).
    public let bundle: LeftoverItem
    public let leftovers: [LeftoverItem]
    public let integrity: BundleIntegrity

    public init(
        app: InstalledApp,
        bundle: LeftoverItem,
        leftovers: [LeftoverItem],
        integrity: BundleIntegrity = .unverified
    ) {
        self.app = app
        self.bundle = bundle
        self.leftovers = leftovers
        self.integrity = integrity
    }

    public var items: [LeftoverItem] { [bundle] + leftovers }

    /// App bundle + exact matches; possible matches start unchecked. When another bundle claims the
    /// same identifier, the leftovers may belong to that other app, so only the bundle is preselected.
    public var defaultSelection: Set<URL> {
        guard !integrity.hasDuplicates else { return [bundle.url] }
        return Set(items.filter { $0.confidence == .exact }.map(\.url))
    }

    public func totalSize(of selection: Set<URL>) -> Int64 {
        let paths = Set(selection.map(\.standardizedFileURL.path))
        return items.filter { paths.contains($0.url.path) }.reduce(0) { $0 + $1.sizeInBytes }
    }
}

/// What actually happened during `uninstall`.
public struct UninstallReport: Sendable, Hashable {
    public struct Trashed: Sendable, Hashable {
        public let item: LeftoverItem
        /// Location inside the Trash, when FileManager reports it.
        public let trashURL: URL?
    }

    public struct Failure: Sendable, Hashable {
        public let url: URL
        public let error: UninstallError
        public var reason: String { error.localizedDescription }
    }

    public let app: InstalledApp
    public let trashed: [Trashed]
    public let failures: [Failure]

    public var reclaimedBytes: Int64 { trashed.reduce(0) { $0 + $1.item.sizeInBytes } }
    public var removedAppBundle: Bool { trashed.contains { $0.item.kind == .appBundle } }
    public var succeeded: Bool { failures.isEmpty }
}

// MARK: - Dependencies

/// Reports whether an app is currently running.
public protocol RunningAppChecking: Sendable {
    func isRunning(bundleIdentifier: String) async -> Bool
}

public struct WorkspaceRunningAppChecker: RunningAppChecking {
    public init() {}

    public func isRunning(bundleIdentifier: String) async -> Bool {
        await MainActor.run {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
                .contains { !$0.isTerminated }
        }
    }
}

/// Moves items to the Trash. Never deletes permanently.
public protocol Trashing: Sendable {
    /// Returns the item's new location in the Trash, if known.
    func trashItem(at url: URL) async throws -> URL?

    /// Same for an app bundle; may stop its helpers and ask for an administrator password.
    func trashAppBundle(at url: URL) async throws -> URL?

    /// Trashes several items, asking for an administrator password at most once. One result per URL.
    func trashItems(at urls: [URL]) async -> [URL: Result<URL?, any Error>]
}

extension Trashing {
    public func trashAppBundle(at url: URL) async throws -> URL? {
        try await trashItem(at: url)
    }

    public func trashItems(at urls: [URL]) async -> [URL: Result<URL?, any Error>] {
        var results: [URL: Result<URL?, any Error>] = [:]
        for url in urls {
            do { results[url] = .success(try await trashItem(at: url)) } catch { results[url] = .failure(error) }
        }
        return results
    }
}

public struct FileManagerTrasher: Trashing {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "Trasher")

    private let shell = AdministratorShell()
    private let launchctl: any CommandRunner = ProcessCommandRunner()

    public init() {}

    /// Unloads a launchd job first, so it stops running. When the item belongs to root (system launchd
    /// jobs, root-owned caches), the standard administrator password dialog moves it instead.
    public func trashItem(at url: URL) async throws -> URL? {
        guard let result = await trashItems(at: [url])[url] else { throw CocoaError(.fileNoSuchFile) }
        return try result.get()
    }

    /// Each item goes to the Trash as the user; the ones only root may move follow after one password prompt.
    public func trashItems(at urls: [URL]) async -> [URL: Result<URL?, any Error>] {
        var results: [URL: Result<URL?, any Error>] = [:]
        var denied: [URL] = []
        for url in urls {
            if let job = LaunchdJobLocation(plist: url), !job.isSystemDomain {
                _ = try? await launchctl.run("/bin/launchctl", arguments: ["bootout", job.domain, job.plist.path])
            }
            do {
                var resulting: NSURL?
                try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
                results[url] = .success(resulting as URL?)
            } catch where Self.isPermissionDenied(error) {
                Self.log("FileManager", error)
                denied.append(url)
            } catch {
                results[url] = .failure(error)
            }
        }
        guard !denied.isEmpty else { return results }
        return results.merging(await trashAsAdministrator(denied)) { _, administrator in administrator }
    }

    /// Unloads and moves every item in one root shell; each item is then checked on disk, because one
    /// failed move must not hide the others.
    private func trashAsAdministrator(_ urls: [URL]) async -> [URL: Result<URL?, any Error>] {
        let trash: URL
        do {
            trash = try FileManager.default.url(for: .trashDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        } catch {
            return Dictionary(uniqueKeysWithValues: urls.map { ($0, .failure(error)) })
        }
        let moves = urls.map { (source: $0, destination: Self.uniqueDestination(for: $0, in: trash)) }
        let command = moves.map { move in
            let unload = LaunchdJobLocation(plist: move.source).map(AdministratorCommand.bootout) ?? ""
            return "\(unload)\(AdministratorCommand.moveItem(move.source, to: move.destination, owner: getuid())); "
        }.joined() + "true"
        let prompt = urls.count == 1
            ? String(coreLocalized: "App Updater needs an administrator password to move \(urls[0].lastPathComponent) to the Trash.")
            : String(coreLocalized: "App Updater needs an administrator password to move \(urls.count) items to the Trash.")
        do {
            try await shell.run(command, prompt: prompt)
        } catch {
            return Dictionary(uniqueKeysWithValues: urls.map { ($0, .failure(error)) })
        }
        let fileManager = FileManager.default
        return Dictionary(uniqueKeysWithValues: moves.map { move in
            let moved = !fileManager.fileExists(atPath: move.source.path) && fileManager.fileExists(atPath: move.destination.path)
            let result: Result<URL?, any Error> = moved
                ? .success(move.destination)
                : .failure(CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: move.source.path]))
            return (move.source, result)
        })
    }

    /// The Trash may already hold an item with the same name.
    private static func uniqueDestination(for url: URL, in trash: URL) -> URL {
        let ext = url.pathExtension
        let base = "\(url.deletingPathExtension().lastPathComponent) \(UUID().uuidString.prefix(8))"
        return trash.appendingPathComponent(ext.isEmpty ? base : "\(base).\(ext)")
    }

    /// The folder or item is not writable by the user: only an administrator can move it.
    static func isPermissionDenied(_ error: any Error) -> Bool {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain,
           [CocoaError.fileWriteNoPermission.rawValue, CocoaError.fileReadNoPermission.rawValue].contains(error.code) {
            return true
        }
        if error.domain == NSPOSIXErrorDomain, [Int(EACCES), Int(EPERM)].contains(error.code) { return true }
        guard let underlying = error.userInfo[NSUnderlyingErrorKey] as? any Error else { return false }
        return isPermissionDenied(underlying)
    }

    /// FileManager cannot ask for authorization, so a refusal goes to the Finder, which can and which
    /// also handles apps with active system extensions. The last resort is moving the bundle as root.
    public func trashAppBundle(at url: URL) async throws -> URL? {
        let survivors = await BundleProcesses(bundle: url).stop()
        guard survivors.isEmpty else { return try await trashAsAdministrator(url, stopping: survivors) }
        do {
            return try await trashItem(at: url)
        } catch {
            Self.log("FileManager", error)
        }
        do {
            return try await NSWorkspace.shared.recycle([url])[url]
        } catch where Self.isCancellation(error) {
            throw error
        } catch {
            Self.log("Finder", error)
        }
        return try await trashAsAdministrator(url, stopping: [])
    }

    private func trashAsAdministrator(_ url: URL, stopping pids: [pid_t]) async throws -> URL {
        let trash = try FileManager.default.url(for: .trashDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let name = url.deletingPathExtension().lastPathComponent
        // A unique name: the Trash may already hold an older copy.
        let destination = trash.appendingPathComponent("\(name) \(UUID().uuidString.prefix(8)).\(url.pathExtension)")
        try await shell.run(
            AdministratorCommand.kill(pids, in: url) + AdministratorCommand.move(url, to: destination),
            prompt: String(coreLocalized: "App Updater needs an administrator password to uninstall \(name).")
        )
        return destination
    }

    public static func isCancellation(_ error: any Error) -> Bool {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain, error.code == CocoaError.userCancelled.rawValue { return true }
        if error.domain == NSOSStatusErrorDomain, error.code == Int(userCanceledErr) { return true }
        guard let underlying = error.userInfo[NSUnderlyingErrorKey] as? any Error else { return false }
        return isCancellation(underlying)
    }

    private static func log(_ step: String, _ error: any Error) {
        let error = error as NSError
        logger.notice("\(step, privacy: .public) refused to trash the item: \(error.domain, privacy: .public) \(error.code)")
    }
}
