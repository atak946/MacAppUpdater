import AppKit
import SwiftUI

/// The "Excluded" tab: ignored apps, skipped versions and version ceilings, each with a way to
/// bring updates back. Replaces the former standalone Excluded page.
struct CoverageExcludedTab: View {
    let rules: [ExcludedRule]
    let search: String
    let icon: @MainActor (String) -> NSImage?
    let onRemove: (ExcludedRule) -> Void

    /// The hovered row also hides the separator of the row below it.
    @State private var hoveredID: ExcludedRule.ID?

    private var shown: [ExcludedRule] {
        let query = SearchQuery(search)
        return query.filter(rules) { [$0.name, $0.bundleID] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(title: String(localized: "Excluded"), summary: Text(summary))
            if rules.isEmpty {
                CoverageSection(head: nil) {
                    CoverageEmptyState(
                        symbol: "eye.slash",
                        title: String(localized: "Nothing excluded"),
                        message: String(localized: "Right-click an update to skip a version, ignore an app or keep it on its current major version.")
                    )
                }
            } else if shown.isEmpty {
                CoverageSection(head: nil) {
                    CoverageEmptyState(
                        symbol: "magnifyingglass",
                        title: String(localized: "No apps match"),
                        message: String(localized: "Try another search term.")
                    )
                }
            } else {
                ForEach(ExcludedRule.Kind.allCases, id: \.self) { kind in
                    let list = shown.filter { $0.kind == kind }
                    if !list.isEmpty { section(kind, list) }
                }
                tip
            }
        }
    }

    private var summary: AttributedString {
        guard !rules.isEmpty else {
            return AttributedString(String(localized: "Nothing is held back — every update App Updater finds is offered."))
        }
        let count = rules.count == 1 ? String(localized: "**1 rule** keeps updates out of your way.")
            : String(localized: "**\(rules.count) rules** keep updates out of your way.")
        let managed = rules.filter(\.isManaged).count
        let tail: String? = switch managed {
        case 0: nil
        case 1: String(localized: "One is set by your organization and can’t be changed here.")
        default: String(localized: "\(managed) are set by your organization and can’t be changed here.")
        }
        return CoverageMarkdown.attributed([count, tail].compactMap { $0 }.joined(separator: " "), size: 13.5)
    }

    private func section(_ kind: ExcludedRule.Kind, _ list: [ExcludedRule]) -> some View {
        CoverageSection(head: CoverageSectionHead(title: kind.title, count: list.count, hint: kind.hint)) {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, rule in
                ExcludedRuleRow(
                    rule: rule, icon: icon(rule.bundleID),
                    showsSeparator: index > 0 && list[index - 1].id != hoveredID,
                    onHoverChange: { hovering in
                        if hovering { hoveredID = rule.id } else if hoveredID == rule.id { hoveredID = nil }
                    }
                ) { onRemove(rule) }
            }
        }
    }

    private var tip: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle").font(.system(size: 13))
            Text("Right-click any update to skip its version, ignore the app or keep it on its current major version.")
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.Palette.textTertiary)
        .padding(.horizontal, 30)
        .padding(.top, 4)
    }
}

/// `.lrow.xrow`: icon · name over bundle id · rule · trailing action (or the "Managed" lock).
private struct ExcludedRuleRow: View {
    let rule: ExcludedRule
    let icon: NSImage?
    let showsSeparator: Bool
    let onHoverChange: (Bool) -> Void
    let onRemove: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            CoverageAppIcon(image: icon)
            title.frame(maxWidth: .infinity, alignment: .leading)
            ruleColumn.frame(width: 210, alignment: .leading)
            action.frame(width: 132, alignment: .trailing)
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .frame(minHeight: 54)
        .background(isHovered ? Theme.Palette.hoverFill : .clear)
        .overlay(alignment: .top) {
            if showsSeparator, !isHovered {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.leading, 60)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
            onHoverChange(hovering)
        }
        .animation(Theme.Motion.hover, value: isHovered)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let name = rule.name {
                Text(name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(rule.bundleID)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .truncationMode(.middle)
            } else {
                Text(rule.bundleID)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .truncationMode(.middle)
                Text("No longer installed")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .lineLimit(1)
    }

    private var ruleColumn: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: rule.kind.symbol)
                .font(.system(size: 11))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(rule.rule).font(.system(size: 12)).foregroundStyle(Theme.Palette.textPrimary)
                if let detail = rule.detail {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(rule.isDetailWarning ? Theme.Palette.warning : Theme.Palette.textTertiary)
                }
            }
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private var action: some View {
        if rule.isManaged {
            HStack(spacing: 5) {
                Image(systemName: "lock").font(.system(size: 10.5))
                Text("Managed")
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(Theme.Palette.sunken))
            .help(String(localized: "Ignored by your organization"))
        } else {
            Button(rule.name == nil ? String(localized: "Remove Rule") : rule.kind.actionTitle, action: onRemove)
                .buttonStyle(.secondary)
                .controlSize(.small)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)
        }
    }
}
