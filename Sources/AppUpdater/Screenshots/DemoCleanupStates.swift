import Foundation
import MaintenanceCore

/// The Cleanup page's demo states, each on its own model so one render doesn't disturb another.
enum DemoCleanupState: String, CaseIterable {
    case start, scanning, confirm, cleaning, done, empty, error
}

@MainActor
extension DemoStage {
    func cleanupModel(_ state: DemoCleanupState) -> CleanupModel {
        let report = DemoFixtures.cleanupReport(home: FileManager.default.homeDirectoryForCurrentUser, now: Date())
        let model: CleanupModel
        switch state {
        case .start, .confirm:
            model = make(DemoCleanupScanner(report: report))
        case .scanning:
            model = make(DemoCleanupScanner(report: report, stopsAfter: 7))
            model.startScan()
        case .cleaning:
            model = make(DemoCleanupScanner(report: report), cleaner: DemoCleaner(stopsAfter: 10))
            Task { await model.scan(); await model.cleanSelected() }
        case .done:
            model = make(DemoCleanupScanner(report: report), cleaner: DemoCleaner(failing: [
                "Spotify": String(localized: "In use by Spotify. Quit Spotify and run Cleanup again."),
                "Docker": String(localized: "Permission denied — owned by root."),
            ]))
            Task { await model.scan(); await model.cleanSelected() }
        case .empty:
            model = make(DemoCleanupScanner(report: CleanupScanReport(groups: [], scannedAt: Date())))
            model.startScan()
        case .error:
            model = make(DemoCleanupScanner(report: report, failure: "The folder “~/Library/Containers” couldn't be read."))
            model.startScan()
        }
        if state == .confirm { model.startScan() }
        return model
    }

    private func make(_ scanner: DemoCleanupScanner, cleaner: DemoCleaner = DemoCleaner()) -> CleanupModel {
        let model = CleanupModel(scanner: scanner, cleaner: cleaner, defaults: environment.defaults)
        let urls = bundleURLs
        model.appLocator = { urls[$0] }
        return model
    }
}
