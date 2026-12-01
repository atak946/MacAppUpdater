import AppUpdaterCore
import SwiftUI

/// The scrolling report column: headline, glance, warnings, then the library sections.
struct InsightsReportPage: View {
    let content: InsightsPageContent
    let state: InsightsPageState
    let selection: String?
    let actions: WarningRowActions
    let onJump: (String) -> Void

    private var hasNoMatches: Bool {
        !SearchQuery(state.search).isEmpty && content.report.apps.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InsightsHeadline(content: content)
            InsightsGlance(content: content, onJump: onJump)
            if hasNoMatches {
                noMatches
            } else {
                InsightsWarningsList(content: content, state: state, selection: selection, actions: actions)
                    .id(InsightsAnchor.warnings)
                InsightsLibrary(content: content, onSelectApp: actions.selectApp)
            }
        }
    }

    private var noMatches: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.Palette.textTertiary)
            Text("No apps match “\(state.search)”.").foregroundStyle(Theme.Palette.textSecondary)
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .demoCard()
        .padding(.horizontal, 20)
    }
}

/// `#warnings`: title with the active count and the severity filter, one section per kind, the
/// all-clear card when nothing is active, and the dismissed bar.
struct InsightsWarningsList: View {
    let content: InsightsPageContent
    @Bindable var state: InsightsPageState
    let selection: String?
    let actions: WarningRowActions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
            if content.isClear {
                allClear.padding(.top, 10)
            } else {
                ForEach(content.groups) { group in
                    WarningCategorySection(
                        group: group,
                        isCollapsed: content.isCollapsed(group),
                        isHidden: content.isHidden(group),
                        isDismissed: content.isDismissed,
                        selection: selection,
                        actions: actions
                    )
                    .padding(.top, 10)
                }
            }
            if content.dismissedCount > 0 || content.hiddenKindCount > 0 {
                dismissedBar
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: Head

    private var head: some View {
        HStack(spacing: 10) {
            Text("Warnings")
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.075)
                .foregroundStyle(Theme.Palette.textPrimary)
            if content.active.count > 0 {
                Text("\(content.active.count)")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            Spacer(minLength: 0)
            if !content.isClear {
                DemoSegmented(items: filterItems, selection: $state.filter)
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 2)
        .frame(minHeight: 26)
        .padding(.bottom, 6)
    }

    private var filterItems: [DemoSegmented<InsightsSeverityFilter>.Item] {
        let critical = content.activeCount(.critical)
        return [
            .init(option: .all, title: String(localized: "All"), count: content.activeCount(.all)),
            .init(option: .critical, title: String(localized: "Critical"), count: critical,
                  countTint: critical > 0 ? Theme.Palette.danger : nil),
            .init(option: .warning, title: String(localized: "Attention"), count: content.activeCount(.warning)),
            .init(option: .info, title: String(localized: "Info"), count: content.activeCount(.info)),
        ]
    }

    // MARK: All clear and dismissed

    private var allClear: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.Palette.success)
                .accessibilityHidden(true)
            Text("No active warnings. Everything you dismissed stays hidden until the situation changes.")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .demoCard()
    }

    private var dismissedBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.slash")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
            Text(dismissedText)
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: 0)
            Button(state.showsDismissed ? String(localized: "Hide Dismissed") : String(localized: "Show Dismissed")) {
                withAnimation(Theme.Motion.content) { state.showsDismissed.toggle() }
            }
            .buttonStyle(.plainText)
            Button(String(localized: "Restore All"), action: actions.restoreAll)
                .buttonStyle(.secondary)
        }
        .controlSize(.small)
        .padding(.horizontal, 6)
        .frame(height: 32)
        .padding(.top, 12)
    }

    private var dismissedText: String {
        let dismissed = String(localized: "\(content.dismissedCount) dismissed")
        let hidden = content.hiddenKindCount
        guard hidden > 0 else { return dismissed }
        let kinds = hidden == 1 ? String(localized: "1 kind hidden") : String(localized: "\(hidden) kinds hidden")
        return "\(dismissed) · \(kinds)"
    }
}
