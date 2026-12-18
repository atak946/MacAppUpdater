import AppUpdaterCore
import Foundation
import os

/// Finds apps in `/Applications` and `~/Applications` that Spotlight says were last opened longer
/// ago than the threshold. Apps without a last-used date are never listed (unknown is not unused).
/// Skipped: Apple apps, App Updater itself, running apps and Setapp apps. Mac App Store apps are
/// listed (they can be downloaded again from the store).
public struct UnusedAppsPrefetcher: CleanupPrefetching {
    /// 180 days.
    public static let defaultThreshold: TimeInterval = 180 * 24 * 60 * 60

    private static let logger = Logger(subsystem: "com.macappupdater", category: "UnusedAppsPrefetcher")

    private let locations: AppBundleLocations
    private let threshold: TimeInterval
    private let now: @Sendable () -> Date
    private let lastUsedDate: @Sendable (URL) -> Date?
    private let uninstaller: AppUninstaller
    private let leftoverScanner: LeftoverScanner
    private let verifier: any SignatureVerifying
    private let reader = BundleInfoReader()

    public init(
        locations: AppBundleLocations = AppBundleLocations(),
        threshold: TimeInterval = UnusedAppsPrefetcher.defaultThreshold,
        now: @escaping @Sendable () -> Date = { Date() },
        lastUsedDate: @escaping @Sendable (URL) -> Date? = { AppBundleLocations.spotlightLastUsedDate(of: $0) },
        uninstaller: AppUninstaller = AppUninstaller(),
        leftoverScanner: LeftoverScanner = LeftoverScanner(),
        verifier: any SignatureVerifying = CodeSignatureVerifier()
    ) {
        self.locations = locations
        self.threshold = threshold
        self.now = now
        self.lastUsedDate = lastUsedDate
        self.uninstaller = uninstaller
        self.leftoverScanner = leftoverScanner
        self.verifier = verifier
    }

    public func items() async throws -> [CleanupItem] {
        let running = await RunningApplications.current()
        let cutoff = now().addingTimeInterval(-threshold)
        var found: [CleanupItem] = []
        for url in locations.candidateAppBundles() {
            try Task.checkCancellation()
            if let item = await item(for: url, cutoff: cutoff, running: running) { found.append(item) }
        }
        Self.logger.info("Unused apps: \(found.count) not opened in \(Int(threshold / 86_400)) days")
        return found.sorted { $0.sizeInBytes > $1.sizeInBytes }
    }

    private func item(for url: URL, cutoff: Date, running: RunningApplications) async -> CleanupItem? {
        guard !url.path.localizedCaseInsensitiveContains("Setapp"),
              let app = try? reader.read(appAt: url),
              uninstaller.refusal(for: app) == nil,
              !running.bundleIdentifiers.contains(app.bundleIdentifier),
              !running.hasApp(at: url),
              let lastUsed = lastUsedDate(url), lastUsed < cutoff
        else { return nil }
        guard await !verifier.isApplePlatformCode(url) else { return nil }
        return CleanupItem(
            url: url.standardizedFileURL,
            category: .unusedApps,
            displayName: app.name,
            sizeInBytes: await size(of: app),
            lastAccessed: lastUsed,
            ownerBundleIdentifier: app.bundleIdentifier
        )
    }

    /// Bundle plus the leftovers the Uninstall feature selects by default (exact matches).
    private func size(of app: InstalledApp) async -> Int64 {
        let scanner = leftoverScanner
        return await Task.detached(priority: .utility) {
            let leftovers = scanner.scan(bundleIdentifier: app.bundleIdentifier, appName: app.name, appURL: app.url)
                .filter { $0.confidence == .exact }
                .reduce(Int64(0)) { $0 + $1.sizeInBytes }
            return AppBundleLocations.allocatedSize(of: app.url) + leftovers
        }.value
    }
}
