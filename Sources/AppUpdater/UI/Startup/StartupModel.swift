import AppKit
import Foundation
import MaintenanceCore
import Observation
import os

/// Drives the Startup Items screen: scanning launchd jobs and toggling user LaunchAgents.
@MainActor
@Observable
final class StartupModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    static let loginItemsSettingsURL = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")

    private(set) var state: State = .idle
    private(set) var items: [StartupItem] = []
    /// Legacy "Open at Login" apps; nil when macOS doesn't let the app read them.
    private(set) var loginItems: [BackgroundLoginItem]?
    /// Items with a launchctl change in flight.
    private(set) var pendingIDs: Set<StartupItem.ID> = []
    /// Last failed change, shown as a banner until dismissed.
    var actionError: StartupActionFailure?
    /// Apple's own jobs are hidden unless the user asks for them.
    var showsAppleItems = false

    private let scanner: any StartupScanning
    private let controller: any StartupControlling
    private let logger = Logger(subsystem: "com.macappupdater", category: "StartupModel")
    /// Bounded so icons for bundles that come and go don't accumulate for the app's lifetime.
    @ObservationIgnored private let iconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 200
        return cache
    }()

    init(scanner: any StartupScanning, controller: any StartupControlling) {
        self.scanner = scanner
        self.controller = controller
    }

    // MARK: Derived

    /// Items after the Apple toggle; the page filters and sorts these further.
    var visibleItems: [StartupItem] {
        showsAppleItems ? items : items.filter { !$0.isAppleItem }
    }

    var isLoading: Bool { state == .loading }

    /// Nothing to show yet: the first scan hasn't finished (or a refresh is reading again).
    var isReading: Bool { state == .idle || state == .loading }

    // MARK: Loading

    /// Scans once; later calls are ignored until `refresh()`.
    func loadIfNeeded() async {
        guard state == .idle else { return }
        await refresh()
    }

    func refresh() async {
        guard state != .loading else { return }
        state = .loading
        let scanner = self.scanner
        // The scanner runs Process and SecStaticCode work off the main actor.
        let result = await Task.detached(priority: .userInitiated) { await scanner.scan() }.value
        items = result.items
        loginItems = result.loginItems
        state = .loaded
        logger.info("Found \(result.items.count, privacy: .public) startup items")
    }

    // MARK: Actions

    func setEnabled(_ enabled: Bool, for item: StartupItem) async {
        guard item.isControllable, !pendingIDs.contains(item.id) else { return }
        pendingIDs.insert(item.id)
        defer { pendingIDs.remove(item.id) }
        do {
            let updated = try await controller.setEnabled(enabled, for: item)
            items = items.map { $0.id == updated.id ? updated : $0 }
        } catch StartupControlError.cancelled {
            // Dismissing the password prompt is a choice, not an error.
            logger.info("Changing \(item.label, privacy: .public) was cancelled")
        } catch {
            logger.error("Changing \(item.label, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            let title = enabled
                ? String(localized: "Couldn’t switch on \(item.label).")
                : String(localized: "Couldn’t switch off \(item.label).")
            actionError = StartupActionFailure(title: title, detail: error.localizedDescription)
        }
    }

    /// Moves the job's plist to the Trash (Finder asks for a password when the folder needs one), then rescans.
    func remove(_ item: StartupItem) async {
        guard item.isControllable, !pendingIDs.contains(item.id) else { return }
        pendingIDs.insert(item.id)
        defer { pendingIDs.remove(item.id) }
        do {
            try await Self.moveToTrash(item.plistURL)
            logger.info("Moved \(item.label, privacy: .public) to the Trash")
        } catch {
            logger.error("Removing \(item.label, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            actionError = StartupActionFailure(
                title: String(localized: "Couldn’t remove \(item.label)."), detail: error.localizedDescription
            )
            return
        }
        await refresh()
    }

    private nonisolated static func moveToTrash(_ url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            NSWorkspace.shared.recycle([url]) { @Sendable _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    func isPending(_ item: StartupItem) -> Bool { pendingIDs.contains(item.id) }

    func revealInFinder(_ item: StartupItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.plistURL])
    }

    func revealExecutable(_ item: StartupItem) {
        guard let url = item.executableURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func copyLabel(_ item: StartupItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.label, forType: .string)
    }

    func openLoginItemsSettings() {
        guard let url = Self.loginItemsSettingsURL else { return }
        NSWorkspace.shared.open(url)
    }

    /// Owning app's icon; nil when no app was found (the row shows the kind symbol).
    func icon(for item: StartupItem) -> NSImage? {
        guard let url = item.appBundleURL else { return nil }
        let key = url.path as NSString
        if let cached = iconCache.object(forKey: key) { return cached }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        iconCache.setObject(image, forKey: key)
        return image
    }
}

/// A failed launchctl change: a sentence for the banner and the tool's own message under it.
struct StartupActionFailure: Equatable {
    let title: String
    let detail: String
}
