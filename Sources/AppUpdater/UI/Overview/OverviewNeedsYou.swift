import AppUpdaterCore
import SwiftUI

/// "Needs you": every open item across the app in one prioritized card.
struct OverviewNeedsYouSection: View {
    let tasks: [OverviewTask]
    let viewModel: UpdatesViewModel
    let onDismiss: (OverviewTask) -> Void

    /// Rows shown before "Show N more"; keeps Health above the fold.
    private static let collapsedLimit = 5
    @State private var isExpanded = false

    private var shown: [OverviewTask] {
        isExpanded ? tasks : Array(tasks.prefix(Self.collapsedLimit))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OverviewSectionHeader(title: String(localized: "Needs you"), count: tasks.count { !$0.isDone }) {
                OverviewMetaText(text: String(localized: "Most urgent first"))
            }
            VStack(spacing: 0) {
                if tasks.isEmpty {
                    emptyRow
                } else {
                    let rows = shown
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, task in
                        OverviewTaskRow(
                            task: task, viewModel: viewModel,
                            showsSeparator: index > 0 && !Self.isHighlighted(rows[index - 1]),
                            onDismiss: { onDismiss(task) }
                        )
                    }
                    if tasks.count > Self.collapsedLimit { moreRow }
                }
            }
            .overviewCard()
        }
    }

    /// The tinted critical row needs no separator below it.
    private static func isHighlighted(_ task: OverviewTask) -> Bool {
        task.severity == .critical && !task.isDone
    }

    private var moreRow: some View {
        Button {
            withAnimation(Theme.Motion.content) { isExpanded.toggle() }
        } label: {
            HStack(spacing: 4) {
                Text(isExpanded
                     ? String(localized: "Show less")
                     : String(localized: "Show \(tasks.count - Self.collapsedLimit) more"))
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down").font(.system(size: 8.5, weight: .semibold))
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.Palette.brand)
            .frame(maxWidth: .infinity, minHeight: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Rectangle().fill(OverviewStyle.separator).frame(height: 0.5) }
    }

    private var emptyRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle").foregroundStyle(Theme.Palette.success)
            Text("You’re all caught up. App Updater keeps checking in the background.")
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
    }
}

/// One item: severity, icon, what + why, area, action, and ✕ on hover.
private struct OverviewTaskRow: View {
    let task: OverviewTask
    let viewModel: UpdatesViewModel
    let showsSeparator: Bool
    let onDismiss: () -> Void

    @State private var isHovered = false

    private enum Metrics {
        static let severity: CGFloat = 14
        static let media: CGFloat = 32
        static let area: CGFloat = 92
        static let action: CGFloat = 112
        static let dismiss: CGFloat = 24
        static let gap: CGFloat = 12
        static let height: CGFloat = 58
        /// Separator starts under the text: 14 + 14 + 12 + 32 = 72.
        static let separatorInset: CGFloat = 72
    }

    var body: some View {
        HStack(spacing: Metrics.gap) {
            severityMark.frame(width: Metrics.severity)
            media.opacity(task.isDone ? 0.55 : 1)
            text.frame(maxWidth: .infinity, alignment: .leading)
            Text(task.area)
                .font(.system(size: 12))
                .foregroundStyle(OverviewStyle.label3)
                .lineLimit(1)
                .frame(width: Metrics.area, alignment: .trailing)
            action.frame(width: Metrics.action, alignment: .trailing)
            dismissButton.frame(width: Metrics.dismiss)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(minHeight: Metrics.height)
        .background(background)
        .overlay(alignment: .top) {
            if showsSeparator && !isHovered {
                Rectangle().fill(OverviewStyle.separator).frame(height: 0.5).padding(.leading, Metrics.separatorInset)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
    }

    private var isCritical: Bool { task.severity == .critical && !task.isDone }

    private var background: Color {
        if isCritical { return OverviewStyle.criticalFill }
        return isHovered ? OverviewStyle.hover : .clear
    }

    @ViewBuilder
    private var severityMark: some View {
        if task.isDone {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.Palette.success)
        } else {
            switch task.severity {
            case .critical: Circle().fill(Theme.Palette.danger).frame(width: 8, height: 8)
            case .warning: Circle().fill(Theme.Palette.warning).frame(width: 8, height: 8)
            case .info: Circle().strokeBorder(OverviewStyle.label3, lineWidth: 1.5).frame(width: 8, height: 8)
            }
        }
    }

    @ViewBuilder
    private var media: some View {
        switch task.media {
        case .app(let image): OverviewAppIcon(image: image)
        case .symbol(let symbol): OverviewGlyph(symbol: symbol)
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(task.title)
                .font(.system(size: 13, weight: task.isDone ? .medium : .semibold))
                .foregroundStyle(task.isDone ? Theme.Palette.textSecondary : Theme.Palette.textPrimary)
            Text(task.reason)
                .font(.system(size: 11.5))
                .foregroundStyle(task.isDone ? OverviewStyle.label3 : Theme.Palette.textSecondary)
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .help(task.reason)
    }

    @ViewBuilder
    private var action: some View {
        if task.isDone {
            Label("Done", systemImage: "checkmark")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.Palette.success)
        } else {
            switch task.action {
            case .install(let update):
                UpdateRowView(update: update, viewModel: viewModel).tableActionOnly()
                    .controlSize(.small)
            case .perform(let title, let isPrimary, let run):
                if isPrimary {
                    Button(title, action: run).buttonStyle(.primary).controlSize(.small)
                } else {
                    Button(title, action: run).buttonStyle(.secondary).controlSize(.small)
                }
            }
        }
    }

    private var dismissButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isHovered ? 1 : 0)
        .help(task.isDone ? String(localized: "Clear") : String(localized: "Not now"))
        .accessibilityLabel(Text(task.isDone ? LocalizedStringKey("Clear") : LocalizedStringKey("Not now")))
    }
}
