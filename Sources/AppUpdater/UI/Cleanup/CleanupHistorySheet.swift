import MaintenanceCore
import SwiftUI

/// Past cleanups, newest first, with Put Back for what is still in the Trash.
struct CleanupHistorySheet: View {
    let model: CleanupModel

    @Environment(\.dismiss) private var dismiss
    @State private var expanded: Set<CleanupHistoryEntry.ID> = []

    var body: some View {
        VStack(spacing: 0) {
            header
            if let report = model.lastRestoreReport { CleanupRestoreFailureNotice(report: report) }
            list
            footer
        }
        .frame(width: 600, height: 560)
        .background(Theme.Palette.canvas)
        .environment(\.isOnBackdrop, false)
        .task { await model.loadHistory() }
    }

    private var header: some View {
        HStack(spacing: 14) {
            DemoGlyph(symbol: "clock.arrow.circlepath", size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text("Cleanup History")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text("Items moved to the Trash can be put back where they were until you empty the Trash.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 22, leading: 24, bottom: 14, trailing: 24))
    }

    @ViewBuilder
    private var list: some View {
        Group {
            if model.historyEntries.isEmpty {
                ApplicationsEmptyView(
                    symbol: "clock",
                    title: String(localized: "No cleanups yet"),
                    message: String(localized: "Each cleanup is listed here, so you can put items back later.")
                )
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(model.historyEntries) { entry in
                            CleanupHistoryEntryCard(model: model, entry: entry, isExpanded: expansion(for: entry.id))
                        }
                    }
                    .padding(EdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16))
                }
            }
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if model.isRestoring {
                ProgressView().controlSize(.small)
                Text("Putting back…").font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer(minLength: 8)
            Button("Done") { dismiss() }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.Palette.surface)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private func expansion(for id: CleanupHistoryEntry.ID) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(id) },
            set: { expanded = $0 ? expanded.union([id]) : expanded.subtracting([id]) }
        )
    }
}

/// One past cleanup: date, size, item count and categories, expandable to its items.
private struct CleanupHistoryEntryCard: View {
    let model: CleanupModel
    let entry: CleanupHistoryEntry
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(spacing: 0) {
            summary
            if isExpanded {
                ForEach(entry.items) { item in
                    CleanupHistoryItemRow(model: model, entry: entry, item: item)
                        .overlay(alignment: .top) { DemoRowSeparator(leading: 46) }
                }
            }
        }
        .demoCard()
    }

    private var summary: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.Palette.textTertiary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .frame(width: 12)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 13, weight: .medium))
                Text(details)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(CleanupFormat.bytes(entry.reclaimedBytes))
                .font(.system(size: 12.5, weight: .medium).monospacedDigit())
            Button("Put Back") { model.startPutBack(entry) }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .disabled(!entry.canPutBack || model.isBusy)
                .help(entry.canPutBack ? String(localized: "Put back every item still in the Trash") : String(localized: "Nothing left to put back"))
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Theme.Motion.content) { isExpanded.toggle() } }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(isExpanded ? Text("Hide items") : Text("Show items"))
    }

    private var details: String {
        let titles = entry.categories.prefix(3).map(\.title)
        let more = entry.categories.count - titles.count
        let list = more > 0
            ? String(localized: "\(titles.joined(separator: ", ")) and \(more) more")
            : titles.joined(separator: ", ")
        return String(localized: "\(entry.items.count) items · \(list)")
    }
}

/// One item of a past cleanup, with its own Put Back.
private struct CleanupHistoryItemRow: View {
    let model: CleanupModel
    let entry: CleanupHistoryEntry
    let item: CleanupHistoryItem

    var body: some View {
        HStack(spacing: 10) {
            CleanupGlyph(category: item.category, size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.displayName).font(.system(size: 12.5))
                Text(item.originalPath)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .truncationMode(.head)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            status
            Text(CleanupFormat.bytes(item.sizeInBytes))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 64, alignment: .trailing)
            Button { model.startPutBack(item, in: entry) } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(IconButtonStyle())
                .disabled(!item.canPutBack || model.isBusy)
                .help("Put Back")
                .accessibilityLabel(Text("Put back \(item.displayName)"))
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: 40)
    }

    @ViewBuilder
    private var status: some View {
        if item.isRestored {
            DemoBadge(title: String(localized: "Put back"), symbol: "checkmark", tint: Theme.Palette.success)
        } else if item.trashedPath == nil {
            DemoBadge(title: String(localized: "Deleted permanently"), tint: Theme.Palette.danger, isMuted: true)
        }
    }
}

/// Items the latest Put Back left where they were, and why.
private struct CleanupRestoreFailureNotice: View {
    let report: CleanupRestoreReport

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("\(report.failed.count) items couldn't be put back", systemImage: "exclamationmark.triangle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Palette.warning)
            ForEach(report.failed.prefix(4), id: \.item.id) { failure in
                Text(verbatim: "\(failure.item.displayName): \(failure.reason.message)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }
}

extension CleanupRestoreFailureReason {
    /// Why an item stayed in the Trash, for the history sheet.
    var message: String {
        switch self {
        case .notRestorable: String(localized: "It can't be put back.")
        case .missingFromTrash: String(localized: "It's no longer in the Trash.")
        case .originalOccupied: String(localized: "Something else is already at its original location.")
        case .parentMissing: String(localized: "Its original folder no longer exists.")
        case .moveFailed(let reason): reason
        }
    }
}
