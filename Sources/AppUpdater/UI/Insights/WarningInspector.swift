import AppKit
import AppUpdaterCore
import SwiftUI

/// Right-hand inspector (demo `#insp`): the selected warning's app, its severity, what it means →
/// why it matters → what you can do, the facts behind it, and the actions that resolve or silence it.
struct WarningInspector: View {
    let entry: AppWarningEntry?
    let insight: AppInsight?
    let isDismissed: Bool
    let actions: WarningRowActions

    var body: some View {
        Group {
            if let entry {
                detail(entry)
            } else {
                Text("Select a warning to see what it means and what to do.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }

    private func detail(_ entry: AppWarningEntry) -> some View {
        let severity = entry.warning.severity
        let copy = entry.warning.kind.category.copy
        return InspectorLayout {
            InspectorHero(
                title: entry.app.name,
                subtitle: "\(entry.app.shortVersion) · \(WarningFacts.source(of: entry.app))"
            ) {
                WarningAppIcon(app: entry.app, severity: severity, size: 64, ringColor: Theme.Palette.surface)
            } badge: {
                DemoBadge(
                    title: "\(InsightsStyle.label(for: severity)) · \(entry.warning.title)",
                    symbol: InsightsStyle.outlineSymbol(for: severity),
                    tint: InsightsStyle.tint(for: severity),
                    isMuted: severity == .info
                )
            }
            WarningFlow(copy: copy, effectTint: InsightsStyle.tint(for: severity))
            WarningFactList(facts: WarningFacts.facts(for: entry, insight: insight))
        } footer: {
            footer(entry)
        }
    }

    @ViewBuilder
    private func footer(_ entry: AppWarningEntry) -> some View {
        HStack(spacing: 8) {
            Button { actions.selectApp(entry.app) } label: { Text("Show App").frame(maxWidth: .infinity) }
                .buttonStyle(.secondary)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([entry.app.url])
            } label: { Text("Reveal in Finder").frame(maxWidth: .infinity) }
                .buttonStyle(.secondary)
        }
        HStack(spacing: 8) {
            if isDismissed {
                Button { actions.restore(entry) } label: { Text("Restore").frame(maxWidth: .infinity) }
                    .buttonStyle(.secondary)
            } else {
                Button { actions.dismiss(entry) } label: {
                    HStack(spacing: 6) {
                        Text("Dismiss")
                        ToolbarKeyCap(keys: "⌫")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                .help(String(localized: "Dismiss this warning  ⌫"))
                Button { actions.hideCategory(entry.warning.kind.category) } label: {
                    Text("Hide This Kind").frame(maxWidth: .infinity)
                }
                .buttonStyle(.plainText)
                .help(String(localized: "Hide every “\(entry.warning.kind.category.copy.title)” warning  ⌘⌫"))
            }
        }
        .padding(.top, 8)
        InspectorHints(hints: [(["↑", "↓"], String(localized: "move")), (["⌘↩"], String(localized: "show app"))])
    }
}

/// `.flow`: three steps joined by a hairline; "Why it matters" takes the severity color, the fix the accent.
private struct WarningFlow: View {
    let copy: WarningCategoryCopy
    let effectTint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            step(String(localized: "What this means"), text: copy.meaning, tint: nil, isFirst: true)
            step(String(localized: "Why it matters"), text: copy.impact, tint: effectTint, isFirst: false)
            step(String(localized: "What you can do"), text: copy.remedy, tint: Theme.Palette.brand, isFirst: false)
        }
        .padding(.top, 2)
        .padding(.bottom, 12)
    }

    private func step(_ title: String, text: String, tint: Color?, isFirst: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.22)
                .foregroundStyle(tint ?? Theme.Palette.textTertiary)
            Text(text)
                .font(.system(size: 12.5))
                .lineSpacing(3)
                .foregroundStyle(Theme.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topLeading) { marker(tint: tint, isFirst: isFirst) }
    }

    /// The dot (hollow for the cause) and, after the first step, the connector from the step above.
    private func marker(tint: Color?, isFirst: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            if !isFirst {
                Rectangle()
                    .fill(Theme.Palette.hairlineStrong)
                    .frame(width: 0.5, height: 12)
                    .offset(x: 7.25, y: -8)
            }
            Group {
                if let tint {
                    Circle().fill(tint)
                } else {
                    Circle().strokeBorder(Theme.Palette.textTertiary, lineWidth: 1.5)
                }
            }
            .frame(width: 7, height: 7)
            .offset(x: 4, y: 6)
        }
    }
}

/// `.kv`: label / value pairs; identifiers in monospace, the changed one in red, paths on their own line.
private struct WarningFactList: View {
    let facts: [WarningFact]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(facts) { fact in
                if fact.style == .block {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(fact.label).foregroundStyle(Theme.Palette.textSecondary)
                        value(fact)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(fact.label).foregroundStyle(Theme.Palette.textSecondary).fixedSize()
                        Spacer(minLength: 0)
                        value(fact)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                }
            }
        }
        .font(.system(size: 12))
        .textSelection(.enabled)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    @ViewBuilder
    private func value(_ fact: WarningFact) -> some View {
        switch fact.style {
        case .plain:
            Text(fact.value).font(.system(size: 12)).foregroundStyle(Theme.Palette.textPrimary)
        case .mono, .block:
            Text(fact.value).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.Palette.textSecondary)
        case .changed:
            Text(fact.value).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.Palette.danger)
        }
    }
}
