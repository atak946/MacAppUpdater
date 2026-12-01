import MaintenanceCore
import SwiftUI

/// Right-hand inspector (demo `.inspector`): explains the selected check, the leftover permissions or
/// one app's permissions, with the matching action in the footer.
struct SecurityInspector: View {
    let model: SecurityModel
    let content: SecurityPageContent
    let selection: SecuritySelection?
    let actions: SecurityListActions

    var body: some View {
        Group {
            if model.showsProgress || model.report == nil {
                InspectorEmptyState(
                    symbol: "shield", title: String(localized: "Checking…"),
                    message: String(localized: "Each finding explains what it protects, why it matters and exactly what to change.")
                )
            } else {
                switch selection {
                case .finding(let id)?:
                    if let finding = content.finding(id) { findingInspector(finding) }
                case .app(let client)?:
                    SecurityAppInspector(model: model, entries: content.entries(forClient: client))
                case nil:
                    Color.clear
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }

    @ViewBuilder
    private func findingInspector(_ finding: SecurityFinding) -> some View {
        switch finding.source {
        case .check(let result):
            SecurityCheckInspector(model: model, finding: finding, result: result, onHide: { actions.hide(finding) })
        case .leftoverPermissions(let entries):
            SecurityLeftoverInspector(
                model: model, finding: finding, entries: entries,
                onReview: actions.reviewPermissions, onHide: { actions.hide(finding) }
            )
        }
    }
}

/// One system check: state, importance, what it is, why it matters and what to do.
private struct SecurityCheckInspector: View {
    let model: SecurityModel
    let finding: SecurityFinding
    let result: SecurityCheckResult
    let onHide: () -> Void

    private var tier: SecurityTier { finding.tier }
    private var guidance: SecurityGuidance { finding.guidance }

    var body: some View {
        InspectorLayout {
            InspectorHero(title: finding.title, subtitle: result.kind.place) {
                DemoGlyph(symbol: finding.glyph, size: 64, tint: tier == .needsAction ? Theme.Palette.danger : Theme.Palette.textSecondary)
            } badge: {
                SecurityTierBadge(tier: tier)
            }
            InspectorFacts(rows: [
                .init(label: String(localized: "Found"), value: foundText, tint: foundTint),
                .init(label: String(localized: "Importance"), value: result.severity.title),
            ])
            InspectorGuide(title: String(localized: "What it is"), learnMoreURL: guidance.learnMoreURL) {
                InspectorParagraph(text: guidance.summary)
            }
            if tier != .ok {
                InspectorGuide(title: String(localized: "Why it matters")) { InspectorParagraph(text: guidance.risk) }
            }
            if tier == .ok {
                InspectorGuide(title: String(localized: "If you turn it off")) { InspectorParagraph(text: guidance.risk) }
            } else {
                InspectorGuide(title: String(localized: "What to do")) { InspectorSteps(steps: result.kind.steps) }
            }
        } footer: {
            HStack(spacing: 8) {
                primaryButton.frame(maxWidth: .infinity)
                if tier == .recommended {
                    Button("Hide", action: onHide).buttonStyle(.plainText).help("Hide this recommendation")
                }
            }
            if guidance.actionTitle != nil {
                Label("Checks again when you come back", systemImage: "arrow.clockwise")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .padding(.top, 10)
            }
            InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["↩"], String(localized: "settings")), (["⌘R"], String(localized: "check"))])
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        if let title = guidance.actionTitle {
            let button = Button { model.openSettings(guidance.settingsURL) } label: {
                Text(title).frame(maxWidth: .infinity)
            }
            if tier == .ok { button.buttonStyle(.secondary) } else { button.buttonStyle(.primary) }
        } else {
            Button {} label: { Text("Needs macOS Recovery").frame(maxWidth: .infinity) }
                .buttonStyle(.primary)
                .disabled(true)
        }
    }

    private var foundText: String {
        switch tier {
        case .unknown: String(localized: "Unknown")
        case .ok: result.kind.secureWord
        case .needsAction, .recommended: result.kind.insecureWord
        }
    }

    private var foundTint: Color? {
        switch tier {
        case .needsAction: Theme.Palette.danger
        case .recommended: Theme.Palette.warning
        case .ok: Theme.Palette.success
        case .unknown: nil
        }
    }
}

/// Leftover permissions: every flagged app with its service and a "Remove…" button.
private struct SecurityLeftoverInspector: View {
    let model: SecurityModel
    let finding: SecurityFinding
    let entries: [PermissionEntry]
    let onReview: () -> Void
    let onHide: () -> Void

    var body: some View {
        InspectorLayout {
            InspectorHero(title: finding.title, subtitle: String(localized: "Privacy & Security")) {
                DemoGlyph(symbol: finding.glyph, size: 64)
            } badge: {
                SecurityTierBadge(tier: .recommended)
            }
            InspectorGuide(title: String(localized: "What it is"), isFirst: true) {
                InspectorParagraph(text: finding.guidance.summary)
            }
            InspectorGuide(title: String(localized: "Why it matters")) { InspectorParagraph(text: finding.guidance.risk) }
            InspectorListHeader(title: String(localized: "\(entries.count) permissions"))
            InspectorList(items: entries.map { entry in
                InspectorListItem(
                    id: entry.id, icon: .image(model.icon(for: entry)),
                    title: "\(entry.appName) · \(entry.service.title)",
                    subtitle: entry.flags.sorted { $0.title < $1.title }.first?.reason ?? "",
                    subtitleTint: Theme.Palette.warning,
                    action: { model.openSettings(entry.service.settingsURL) }
                )
            })
        } footer: {
            HStack(spacing: 8) {
                Button(action: onReview) { Text("Show in App Permissions").frame(maxWidth: .infinity) }
                    .buttonStyle(.primary)
                Button("Hide", action: onHide).buttonStyle(.plainText)
            }
            InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["↩"], String(localized: "open settings"))])
        }
    }
}

/// One app: where it is, when it was last opened and every permission it holds.
private struct SecurityAppInspector: View {
    let model: SecurityModel
    let entries: [PermissionEntry]

    var body: some View {
        if let entry = entries.first {
            InspectorLayout {
                InspectorHero(title: entry.appName, subtitle: entry.appURL?.path ?? entry.client) {
                    Image(nsImage: model.icon(for: entry)).resizable().interpolation(.high).frame(width: 64, height: 64)
                } badge: {
                    if let flag = entry.flags.sorted(by: { $0.title < $1.title }).first {
                        DemoBadge(title: flag.title, tint: Theme.Palette.warning)
                    }
                }
                InspectorFacts(rows: [
                    .init(label: String(localized: "Last opened"), value: lastOpened(entry)),
                    .init(label: String(localized: "Installed"), value: entry.appURL == nil
                        ? String(localized: "No — removed") : String(localized: "Yes")),
                    .init(label: String(localized: "Permissions"), value: "\(entries.count)"),
                ])
                InspectorListHeader(title: String(localized: "Can use"))
                InspectorList(items: entries.map { item in
                    InspectorListItem(
                        id: item.id, icon: .glyph(item.service.glyph), title: item.service.title,
                        subtitle: item.isAllowed ? String(localized: "Allowed") : String(localized: "Denied"),
                        subtitleTint: Theme.Palette.textSecondary,
                        action: { model.openSettings(item.service.settingsURL) }
                    )
                })
            } footer: {
                HStack(spacing: 8) {
                    if let url = entry.appURL {
                        Button("Reveal") { SecurityModel.revealInFinder(url) }
                            .buttonStyle(.secondary)
                            .help("Show in Finder")
                    }
                    Button { model.openSettings(entry.service.settingsURL) } label: {
                        Text("Remove Access…").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                }
                InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["↩"], String(localized: "open settings"))])
            }
        }
    }

    private func lastOpened(_ entry: PermissionEntry) -> String {
        guard entry.appURL != nil, let date = entry.lastUsed else { return "—" }
        return SecurityPermissionCopy.relativeDay(date)
    }
}

/// `.insp-badge` for a tier.
struct SecurityTierBadge: View {
    let tier: SecurityTier

    var body: some View {
        switch tier {
        case .needsAction:
            DemoBadge(title: String(localized: "Needs action"), symbol: "exclamationmark.shield", tint: Theme.Palette.danger)
        case .recommended:
            DemoBadge(title: String(localized: "Recommended"), tint: Theme.Palette.warning)
        case .unknown:
            DemoBadge(title: String(localized: "Couldn't check"), tint: Theme.Palette.textSecondary, isMuted: true)
        case .ok:
            DemoBadge(title: String(localized: "Protected"), symbol: "checkmark", tint: Theme.Palette.success)
        }
    }
}
