import AppKit
import AppUpdaterCore
import SwiftUI

/// Everything the inspector can do besides showing facts.
struct CoverageInspectorActions {
    let coverage: CoverageActions
    let recheck: () -> Void
    let install: (AvailableUpdate) -> Void
}

/// The 276 pt right-hand panel explaining the selected untracked app, failed check or tracked app.
struct CoverageInspector: View {
    let report: CoverageReport
    let data: CoverageData
    let selection: CoverageSelection
    let actions: CoverageInspectorActions

    var body: some View {
        Group {
            switch selection {
            case .untracked(let id):
                if let app = report.untracked.first(where: { $0.bundleIdentifier == id }) {
                    CoverageUntrackedInspector(app: app, data: data, actions: actions)
                }
            case .failed(let id):
                if let check = report.failed.first(where: { $0.id == id }) {
                    CoverageFailedInspector(check: check, data: data, actions: actions)
                }
            case .tracked(let kind, let id):
                if let app = report.bySource.first(where: { $0.source == kind })?.apps
                    .first(where: { $0.bundleIdentifier == id }) {
                    CoverageTrackedInspector(app: app, source: kind, data: data, actions: actions)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }
}

/// An app no source recognised: facts, which sources were tried, and the fixes.
private struct CoverageUntrackedInspector: View {
    let app: InstalledApp
    let data: CoverageData
    let actions: CoverageInspectorActions
    @State private var details: AppDetails?

    var body: some View {
        InspectorLayout {
            CoverageInspectorHero(icon: data.icon(for: app), title: app.name, subtitle: app.bundleIdentifier, isMono: true) {
                DemoBadge(title: String(localized: "No update source"), symbol: "questionmark", tint: Theme.Palette.warning)
            }
            InspectorFacts(rows: [
                .init(label: String(localized: "Installed"), value: app.shortVersion),
                .init(label: String(localized: "Location"), value: app.url.deletingLastPathComponent().path),
                .init(label: String(localized: "Size"), value: CoverageFormat.size(details)),
                .init(label: String(localized: "Last checked"), value: data.lastCheckedShort),
            ])
            InspectorListHeader(title: String(localized: "Sources checked"))
            CoverageTriedList(rows: triedRows)
            CoverageInspectorText(markdown: String(
                localized: "If you know where **\(app.name)** is released, map it to that GitHub repository. Otherwise ignore it and update it yourself."
            ))
        } footer: {
            Button { actions.coverage.mapGitHubRepo(app) } label: {
                Text("Map to GitHub…").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            CoverageInspectorLinks {
                DemoLinkButton(title: String(localized: "Search Homebrew")) { actions.coverage.searchHomebrew(app) }
                DemoLinkButton(title: String(localized: "Report Missing")) { actions.coverage.reportMissing(app) }
                DemoLinkButton(title: String(localized: "Ignore")) { actions.coverage.ignore(app) }
            }
            InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["⌘G"], String(localized: "map")),
                                   (["⌘⌫"], String(localized: "ignore"))])
        }
        .task(id: app.bundleIdentifier) { details = await data.details(app) }
    }

    /// Nothing matched and nothing failed, so every source answered "not mine".
    private var triedRows: [CoverageTriedList.Row] {
        [
            .init(kind: .sparkle, note: app.sparkleFeedURL == nil
                  ? String(localized: "No feed in Info.plist") : String(localized: "Feed has no newer release")),
            .init(kind: .homebrew, note: String(localized: "No matching cask")),
            .init(kind: .appStore, note: String(localized: "Not from the App Store")),
            .init(kind: .electron, note: String(localized: "Not an Electron app")),
            .init(kind: .github, note: String(localized: "Not mapped"), mapAction: { actions.coverage.mapGitHubRepo(app) }),
        ]
    }
}

/// `.insp-hero` with a monospaced or plain subtitle.
struct CoverageInspectorHero<Badge: View>: View {
    let icon: NSImage
    let title: String
    let subtitle: String
    var isMono = false
    @ViewBuilder var badge: Badge

    var body: some View {
        VStack(spacing: 0) {
            CoverageAppIcon(image: icon, size: 64).padding(.bottom, 10)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(isMono ? .system(size: 11, design: .monospaced) : .system(size: 12))
                .foregroundStyle(isMono ? Theme.Palette.textTertiary : Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.top, 1)
            badge.padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 18)
    }
}

/// `.tried`: one 27 pt line per source with its outcome.
struct CoverageTriedList: View {
    enum Outcome {
        case neutral
        case ok
        case bad
    }

    struct Row: Identifiable {
        let kind: UpdateSourceKind
        let note: String
        var outcome: Outcome = .neutral
        var mapAction: (() -> Void)?
        var id: UpdateSourceKind { kind }
    }

    let rows: [Row]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                HStack(spacing: 8) {
                    Image(systemName: row.kind.coverageSymbol)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .frame(width: 18)
                    Text(row.kind.coverageLabel)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Spacer(minLength: 8)
                    if let map = row.mapAction {
                        DemoLinkButton(title: String(localized: "Map…"), action: map).font(.system(size: 11.5))
                    } else {
                        Text(row.note)
                            .font(.system(size: 11.5, weight: row.outcome == .neutral ? .regular : .medium))
                            .foregroundStyle(color(row.outcome))
                            .lineLimit(1)
                    }
                }
                .frame(height: 27)
            }
        }
        .padding(.bottom, 12)
    }

    private func color(_ outcome: Outcome) -> Color {
        switch outcome {
        case .neutral: Theme.Palette.textTertiary
        case .ok: Theme.Palette.success
        case .bad: Theme.Palette.danger
        }
    }
}

/// `.insp-text`: 12.5 pt explanation with medium-weight names.
struct CoverageInspectorText: View {
    let markdown: String

    var body: some View {
        Text(CoverageMarkdown.attributed(markdown, size: 12.5))
            .font(.system(size: 12.5))
            .lineSpacing(4)
            .foregroundStyle(Theme.Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 14)
    }
}

/// `.insp-foot .links`: centred row of text links under the actions.
struct CoverageInspectorLinks<Links: View>: View {
    @ViewBuilder var links: Links

    var body: some View {
        HStack(spacing: 10) { links }
            .lineLimit(1)
            .minimumScaleFactor(0.9)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
    }
}

enum CoverageFormat {
    /// "184 MB · Apple silicon".
    static func size(_ details: AppDetails?) -> String {
        guard let details, let bytes = details.sizeInBytes else { return "—" }
        let size = bytes.formatted(.byteCount(style: .file))
        guard let kind = architecture(details.executableArchitectures) else { return size }
        return "\(size) · \(kind)"
    }

    static func architecture(_ architectures: [String]) -> String? {
        let hasArm = architectures.contains { $0.hasPrefix("arm64") }
        let hasIntel = architectures.contains("x86_64")
        switch (hasArm, hasIntel) {
        case (true, true): return String(localized: "Universal")
        case (true, false): return String(localized: "Apple silicon")
        case (false, true): return String(localized: "Intel")
        case (false, false): return nil
        }
    }
}
