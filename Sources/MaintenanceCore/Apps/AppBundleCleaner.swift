import AppUpdaterCore
import Foundation
import os

/// Removes `.unusedApps` and `.oldXcodeVersions` items. Unused apps are uninstalled like the
/// Uninstall feature does (bundle plus exact leftovers, administrator approval for protected apps);
/// old Xcode copies are moved to the Trash bundle only. Nothing is deleted permanently.
public struct AppBundleCleaner: CleanupPerforming {
    private static let logger = Logger(subsystem: "com.macappupdater", category: "AppBundleCleaner")
    private static let supportedCategories: Set<CleanupCategory> = [.unusedApps, .oldXcodeVersions]
    private static let userCancelledOSStatus = -128

    private let locations: AppBundleLocations
    private let uninstaller: AppUninstaller
    private let trasher: any Trashing
    private let activeXcode: @Sendable () async -> URL?
    private let reader = BundleInfoReader()

    public init(
        locations: AppBundleLocations = AppBundleLocations(),
        uninstaller: AppUninstaller = AppUninstaller(),
        trasher: any Trashing = FileManagerTrasher(),
        activeXcode: @escaping @Sendable () async -> URL? = { await XcodeSelection.activeXcodeApp() }
    ) {
        self.locations = locations
        self.uninstaller = uninstaller
        self.trasher = trasher
        self.activeXcode = activeXcode
    }

    public func clean(_ items: [CleanupItem]) async -> CleanupResult {
        await clean(items, progress: { _, _ in })
    }

    public func clean(
        _ items: [CleanupItem],
        progress: @escaping @Sendable (CleanupItem, Bool) -> Void
    ) async -> CleanupResult {
        var removed: [CleanupItem] = []
        var failed: [CleanupFailure] = []
        var trashed: [CleanupItem.ID: URL] = [:]
        for item in items {
            switch await cleanOne(item) {
            case .success(let trashURL):
                removed.append(item)
                if let trashURL { trashed[item.id] = trashURL }
                progress(item, true)
            case .failure(let error):
                failed.append(CleanupFailure(item: item, reason: error.message))
                progress(item, false)
            }
        }
        return CleanupResult(removed: removed, failed: failed, trashedLocations: trashed)
    }

    // MARK: One item

    private func cleanOne(_ item: CleanupItem) async -> Result<URL?, AppBundleCleanupError> {
        guard !Task.isCancelled else { return .failure(.init("Cleanup was cancelled.")) }
        let app: InstalledApp
        switch validate(item) {
        case .success(let validated): app = validated
        case .failure(let error):
            Self.logger.error("Rejected \(item.url.lastPathComponent, privacy: .public): \(error.message, privacy: .public)")
            return .failure(error)
        }
        if item.category == .unusedApps { return await uninstall(app) }
        return await trashXcode(app)
    }

    private func validate(_ item: CleanupItem) -> Result<InstalledApp, AppBundleCleanupError> {
        let url = item.url.standardizedFileURL
        guard Self.supportedCategories.contains(item.category) else {
            return .failure(.init("This item is not an app."))
        }
        guard locations.isAllowedAppLocation(url) else {
            return .failure(.init("Only apps in Applications or one of its folders can be removed here."))
        }
        guard !AppBundleLocations.isSymbolicLink(url), AppBundleLocations.isPlainDirectory(url) else {
            return .failure(.init("The app is no longer there."))
        }
        guard let app = try? reader.read(appAt: url) else {
            return .failure(.init("The app's information could not be read."))
        }
        let expectedID = item.category == .oldXcodeVersions ? XcodeSelection.bundleIdentifier : item.ownerBundleIdentifier
        if let expectedID, app.bundleIdentifier != expectedID {
            return .failure(.init("The app on disk changed since the scan."))
        }
        return .success(app)
    }

    // MARK: Unused apps

    private func uninstall(_ app: InstalledApp) async -> Result<URL?, AppBundleCleanupError> {
        do throws(UninstallError) {
            let plan = try await uninstaller.scan(app)
            let report = try await uninstaller.uninstall(plan, selected: plan.defaultSelection)
            guard let bundle = report.trashed.first(where: { $0.item.kind == .appBundle }) else {
                let reason = report.failures.first(where: { $0.url.path == plan.bundle.url.path })?.reason
                    ?? report.failures.first?.reason
                return .failure(.init(reason ?? "The app could not be moved to the Trash."))
            }
            if !report.failures.isEmpty {
                Self.logger.notice(
                    "\(report.failures.count) leftovers of \(app.name, privacy: .public) stayed in place"
                )
            }
            return .success(bundle.trashURL)
        } catch {
            return .failure(.init(error.localizedDescription))
        }
    }

    // MARK: Old Xcode versions

    private func trashXcode(_ app: InstalledApp) async -> Result<URL?, AppBundleCleanupError> {
        let kept = XcodeSelection.keptXcode(active: await activeXcode())
        if XcodeSelection.isSameBundle(app.url, kept) {
            return .failure(.init("This is the Xcode in use (xcode-select), so it is kept."))
        }
        if await RunningApplications.current().hasApp(at: app.url) {
            return .failure(.init("Quit \(app.url.deletingPathExtension().lastPathComponent) and try again."))
        }
        do {
            let trashURL = try await trasher.trashAppBundle(at: app.url)
            Self.logger.info("Trashed \(app.url.lastPathComponent, privacy: .public)")
            return .success(trashURL)
        } catch where Self.isCancellation(error) {
            return .failure(.init("Administrator approval was cancelled."))
        } catch {
            Self.logger.error(
                "Trash failed for \(app.url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            return .failure(.init("Could not move it to the Trash: \(error.localizedDescription)"))
        }
    }

    private static func isCancellation(_ error: any Error) -> Bool {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain, error.code == CocoaError.userCancelled.rawValue { return true }
        if error.domain == NSOSStatusErrorDomain, error.code == userCancelledOSStatus { return true }
        guard let underlying = error.userInfo[NSUnderlyingErrorKey] as? any Error else { return false }
        return isCancellation(underlying)
    }
}

/// Why one app item was not removed; `message` is shown to the user.
struct AppBundleCleanupError: Error, Sendable {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
