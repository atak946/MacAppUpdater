import AppKit
import AppUpdaterCore
import SwiftUI

/// What the inspector's buttons ask the page to do.
struct AppInspectorActions {
    let uninstall: (InstalledApp) -> Void
    let revert: (InstalledApp) -> Void
}

/// Right-hand panel of the Applications page (`.inspector`, 300 pt): hero, update card, hints,
/// what's new, warnings, update settings and details, with Show in Finder / Uninstall… pinned below.
struct AppInspector: View {
    let app: InstalledApp
    let viewModel: UpdatesViewModel
    let actions: AppInspectorActions
    /// Footer content under the actions; the sheet variant puts Done here.
    var showsKeyHints = true

    @State private var details: AppDetails?

    static let width: CGFloat = 300

    var body: some View {
        AppInspectorLayout {
            AppInspectorBody(app: app, viewModel: viewModel, details: details, onRevert: { actions.revert(app) })
        } footer: {
            footer
        }
        .task(id: app.id) {
            details = nil
            details = await viewModel.details(for: app)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button { viewModel.revealInFinder(app) } label: {
                    Label("Show in Finder", systemImage: "arrow.up.forward.square")
                }
                .buttonStyle(.secondary)
                Spacer(minLength: 0)
                if viewModel.canUninstall(app) {
                    Button { actions.uninstall(app) } label: {
                        Label("Uninstall…", systemImage: "trash")
                    }
                    .buttonStyle(.secondary(tint: Theme.Palette.danger))
                }
            }
            .controlSize(.small)
            .labelStyle(AppButtonLabelStyle())
            if showsKeyHints {
                InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["⌘R"], String(localized: "reveal")), (["⌘⌫"], String(localized: "uninstall"))])
            }
        }
    }
}

/// Scrolling body plus pinned footer on the inspector fill with a hairline on the left.
struct AppInspectorLayout<Content: View, Footer: View>: View {
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        InspectorLayout { content } footer: { footer }
            .frame(width: AppInspector.width)
            .frame(maxHeight: .infinity)
            .background(Theme.Palette.surface)
            .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }
}

/// Inspector content shared by the page and the detail sheet.
struct AppInspectorBody: View {
    let app: InstalledApp
    let viewModel: UpdatesViewModel
    let details: AppDetails?
    let onRevert: () -> Void

    private var update: AvailableUpdate? { viewModel.update(for: app) }
    private var status: AppListStatus { viewModel.listStatus(for: app) }

    var body: some View {
        hero
        if viewModel.isIgnoreLocked(app.bundleIdentifier) {
            AppOrganizationNotice(appName: app.name)
        }
        UpdateBanner(app: app, viewModel: viewModel)
        policyHints
        whatsNew
        warnings
        AppUpdateSettings(app: app, viewModel: viewModel, onRevert: onRevert)
        AppInspectorSectionHead(title: String(localized: "Details"))
        AppInfoGrid(
            app: app, details: details, result: viewModel.checkResult(for: app),
            releaseDate: update.flatMap(viewModel.releaseDateLabel(for:))
        )
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 0) {
            Image(nsImage: viewModel.icon(for: app))
                .resizable()
                .interpolation(.high)
                .frame(width: 64, height: 64)
                .padding(.bottom, 10)
                .accessibilityHidden(true)
            Text(app.name)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            if let vendor = AppVendorName.from(copyright: details?.copyright) {
                Text(vendor)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
            Text(verbatim: "\(app.shortVersion) · \(app.bundleIdentifier)")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .padding(.top, 2)
            AppStatusBadge(
                status: status, newVersion: update?.newVersion,
                updaterName: viewModel.vendorManagement(for: app)?.updaterName,
                isExploited: update.map(viewModel.isActivelyExploited) ?? false
            )
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 18)
    }

    // MARK: Sections

    /// `.phints`: auto-install time and version ceiling, under the update card.
    @ViewBuilder
    private var policyHints: some View {
        let autoInstall = update.flatMap(viewModel.autoInstallHint(for:))
        let ceiling = viewModel.exclusions.ceiling(for: app.bundleIdentifier)
        if autoInstall != nil || ceiling != nil {
            VStack(alignment: .leading, spacing: 5) {
                if let autoInstall { hint(autoInstall, symbol: "clock") }
                if let ceiling { hint(String(localized: "Staying on \(ceiling).x"), symbol: "arrow.down.to.line") }
            }
            .padding(.horizontal, 2)
            .padding(.top, -4)
            .padding(.bottom, 14)
        }
    }

    private func hint(_ text: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Theme.Palette.textTertiary)
            Text(text).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    @ViewBuilder
    private var whatsNew: some View {
        if let update, status != .ignored {
            let items = ReleaseNoteHighlights.extract(from: update.releaseNotes)
            if !items.isEmpty || update.releaseNotesURL != nil {
                AppInspectorSectionHead(title: String(localized: "What's new in \(update.newVersion)")) {
                    if let url = update.releaseNotesURL ?? remoteNotesURL(update) {
                        DemoLinkButton(title: String(localized: "Release notes")) { NSWorkspace.shared.open(url) }
                    }
                }
                if !items.isEmpty {
                    AppReleaseHighlights(items: items)
                }
            }
        }
    }

    private func remoteNotesURL(_ update: AvailableUpdate) -> URL? {
        if case .remote(let url)? = update.releaseNotes { return url }
        return nil
    }

    @ViewBuilder
    private var warnings: some View {
        let warnings = viewModel.warnings(for: app)
        if !warnings.isEmpty {
            AppInspectorSectionHead(title: String(localized: "Warnings"), count: warnings.count)
            ForEach(warnings) { warning in
                AppWarningCard(warning: warning)
            }
        }
    }
}

/// `.btn svg.i`: 12 pt glyph before the title, 6 pt apart.
struct AppButtonLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 11.5, weight: .medium))
            configuration.title
        }
    }
}
