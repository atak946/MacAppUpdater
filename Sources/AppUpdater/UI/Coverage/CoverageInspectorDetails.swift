import AppKit
import AppUpdaterCore
import SwiftUI

/// A check that hit an error: whether the app is still updated, each source's outcome and the raw error.
struct CoverageFailedInspector: View {
    let check: FailedCoverageCheck
    let data: CoverageData
    let actions: CoverageInspectorActions

    private var isBlocked: Bool { check.fallbackSource == nil }

    private var facts: [InspectorFacts.Row] {
        var rows: [InspectorFacts.Row] = [
            .init(label: String(localized: "Installed"), value: check.app.shortVersion),
            .init(label: String(localized: "Last attempt"), value: data.lastCheckedShort),
        ]
        if let since = data.failingSince(check.app.bundleIdentifier) {
            rows.append(.init(label: String(localized: "Failing since"), value: since))
        }
        return rows
    }

    var body: some View {
        InspectorLayout {
            CoverageInspectorHero(
                icon: data.icon(for: check.app), title: check.app.name, subtitle: check.app.bundleIdentifier, isMono: true
            ) { badge }
            InspectorFacts(rows: facts)
            InspectorListHeader(title: String(localized: "Sources"))
            CoverageTriedList(rows: sourceRows)
            errorHeader
            errorBox
            CoverageInspectorText(markdown: explanation)
        } footer: {
            HStack(spacing: 8) {
                if isBlocked {
                    primary(String(localized: "Map to GitHub…")) { actions.coverage.mapGitHubRepo(check.app) }
                    Button("Check Again", action: actions.recheck).buttonStyle(.secondary)
                } else {
                    primary(String(localized: "Check Again"), action: actions.recheck)
                    Button("Map to GitHub…") { actions.coverage.mapGitHubRepo(check.app) }.buttonStyle(.secondary)
                }
            }
            CoverageInspectorLinks {
                DemoLinkButton(title: String(localized: "Ignore")) { actions.coverage.ignore(check.app) }
            }
            InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["⌘R"], String(localized: "check again")),
                                   (["⌘C"], String(localized: "copy"))])
        }
    }

    @ViewBuilder
    private var badge: some View {
        if let fallback = check.fallbackSource {
            DemoBadge(title: String(localized: "Updated via \(fallback.coverageLabel)"), symbol: "arrow.triangle.branch",
                      tint: Theme.Palette.warning)
        } else {
            DemoBadge(title: String(localized: "Not updated"), symbol: "xmark.circle", tint: Theme.Palette.danger)
        }
    }

    private var errors: [CoverageCheckError] { check.errors.map(CoverageCheckError.init) }

    /// The plain text copied with "Copy" and ⌘C.
    static func errorText(_ check: FailedCoverageCheck) -> String {
        check.errors.map { CoverageCheckError($0).display }.joined(separator: "\n")
    }

    private var sourceRows: [CoverageTriedList.Row] {
        var rows = errors.compactMap { error in
            error.source.map { CoverageTriedList.Row(kind: $0, note: String(localized: "Error"), outcome: .bad) }
        }
        if let fallback = check.fallbackSource {
            let version = data.latestVersion(check.app.bundleIdentifier) ?? check.app.shortVersion
            rows.append(.init(kind: fallback, note: String(localized: "Working · \(version)"), outcome: .ok))
        } else if !rows.contains(where: { $0.kind == .github }) {
            rows.append(.init(kind: .github, note: String(localized: "Not mapped"),
                              mapAction: { actions.coverage.mapGitHubRepo(check.app) }))
        }
        return rows
    }

    private var errorHeader: some View {
        HStack {
            Text("Error").font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 0)
            DemoLinkButton(title: String(localized: "Copy")) { CoverageClipboard.copy(Self.errorText(check)) }
                .help(String(localized: "Copy error (⌘C)"))
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var errorBox: some View {
        Text(Self.errorText(check))
            .font(.system(size: 11, design: .monospaced))
            .lineSpacing(3)
            .foregroundStyle(Theme.Palette.textPrimary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
            .padding(.bottom, 14)
    }

    private var explanation: String {
        if let fallback = check.fallbackSource {
            return String(localized: "**\(check.app.name)** is still kept current through \(fallback.coverageLabel), so nothing is missed. The failing source is tried again on the next check.")
        }
        return String(localized: "Until a source answers, **\(check.app.name)** isn’t checked for updates. If it keeps failing, mapping the app to its GitHub repository is the lasting fix.")
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(.primary)
    }
}

/// A tracked app: which source keeps it current and whether an update is waiting.
struct CoverageTrackedInspector: View {
    let app: InstalledApp
    let source: UpdateSourceKind
    let data: CoverageData
    let actions: CoverageInspectorActions

    var body: some View {
        let update = data.availableUpdate(app.bundleIdentifier)
        InspectorLayout {
            CoverageInspectorHero(icon: data.icon(for: app), title: app.name, subtitle: app.shortVersion) {
                DemoBadge(title: String(localized: "Tracked via \(source.coverageLabel)"), symbol: source.coverageSymbol,
                          tint: Theme.Palette.success)
            }
            InspectorFacts(rows: [
                .init(label: String(localized: "Source"), value: source.coverageLabel),
                .init(label: String(localized: "Latest"),
                      value: update.map { String(localized: "\($0.newVersion) available") } ?? String(localized: "Up to date"),
                      tint: update == nil ? nil : Theme.Palette.brand),
                .init(label: String(localized: "Last checked"), value: data.lastCheckedShort),
                .init(label: String(localized: "Fallbacks"), value: data.fallbackText(app.bundleIdentifier)),
            ])
            CoverageInspectorText(markdown: String(
                localized: "\(source.coverageDescription). App Updater checks it with every **Check Now** and scheduled check."
            ))
        } footer: {
            HStack(spacing: 8) {
                if let update {
                    Button { actions.install(update) } label: {
                        Text("Update to \(update.newVersion)").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    Button("Show App") { actions.coverage.selectApp(app) }.buttonStyle(.secondary)
                } else {
                    Button { actions.coverage.selectApp(app) } label: { Text("Show App").frame(maxWidth: .infinity) }
                        .buttonStyle(.primary)
                    Button("Check Again", action: actions.recheck).buttonStyle(.secondary)
                }
            }
            CoverageInspectorLinks {
                DemoLinkButton(title: String(localized: "Use a GitHub repository instead…")) {
                    actions.coverage.mapGitHubRepo(app)
                }
            }
            InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["↩"], String(localized: "show app"))])
        }
    }
}

enum CoverageClipboard {
    @MainActor
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
