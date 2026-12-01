import AppUpdaterCore
import SwiftUI

/// Row "More" and context menu (demo `#menu-row`).
struct ApplicationsRowMenu: View {
    let app: InstalledApp
    let viewModel: UpdatesViewModel
    let onShowDetails: () -> Void
    let onRevert: () -> Void
    let onUninstall: () -> Void

    var body: some View {
        if let update = viewModel.update(for: app) {
            Button("Download Manually…", systemImage: "globe") { viewModel.openDownloadPage(update) }
        } else {
            Button("Search the Web for Updates…", systemImage: "magnifyingglass") { viewModel.searchWebForUpdate(app) }
        }
        Button("Show Details", systemImage: "info.circle", action: onShowDetails)
        Button("Show in Finder", systemImage: "folder") { viewModel.revealInFinder(app) }
        if let backup = viewModel.backup(for: app) {
            Button("Revert to \(backup.version)…", systemImage: "arrow.uturn.backward", action: onRevert)
        }
        if let management = viewModel.vendorManagement(for: app) {
            Button("Open \(management.updaterName)", systemImage: "arrow.triangle.2.circlepath") {
                viewModel.openVendorUpdater(management)
            }
        }
        Divider()
        if viewModel.isIgnoreLocked(app.bundleIdentifier) {
            Button("Ignored by your organization", systemImage: "lock") {}
                .disabled(true)
        } else if viewModel.exclusions.isIgnored(app.bundleIdentifier) {
            Button("Stop Ignoring", systemImage: "eye") { viewModel.include(app.bundleIdentifier) }
        } else {
            Button("Ignore Updates", systemImage: "eye.slash") { viewModel.ignore(app) }
        }
        if !app.isFromAppStore {
            ceilingMenu
        }
        if viewModel.canUninstall(app) {
            Divider()
            Button("Uninstall…", systemImage: "trash", role: .destructive, action: onUninstall)
        }
    }

    private var ceilingMenu: some View {
        let options = VersionCeilingOptions(version: app.shortVersion)
        let current = viewModel.exclusions.ceiling(for: app.bundleIdentifier)
        return Menu("Stay on Version", systemImage: "arrow.down.to.line") {
            Button("Stay on \(options.major).x") { viewModel.setCeiling(options.major, for: app) }
            if let minor = options.minor {
                Button("Stay on \(minor).x") { viewModel.setCeiling(minor, for: app) }
            }
            if let current {
                Divider()
                Button("Allow Versions Newer Than \(current).x") { viewModel.setCeiling(nil, for: app) }
            }
        }
    }
}
