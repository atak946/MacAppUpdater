import AppKit
import MaintenanceCore
import SwiftUI

/// Demo `.sheet` + `.scrim` (as on Cleanup): drops from the toolbar to confirm, then shows the
/// items moving to the Trash one by one, then the result.
struct DiskUsageTrashSheet: View {
    let model: DiskUsageModel

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let job = model.trashJob {
            ZStack(alignment: .top) {
                Color.black.opacity(colorScheme == .dark ? 0.42 : 0.16)
                    .contentShape(Rectangle())
                    .onTapGesture { if job.phase != .running { model.cancelTrash() } }
                sheet(job)
            }
            .animation(Theme.Motion.content, value: job.phase)
        }
    }

    private func sheet(_ job: DiskUsageTrashJob) -> some View {
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            header(job)
            if job.phase != .review {
                DiskUsageTrashProgress(job: job).padding(.top, 14)
            }
            DiskUsageTrashList(job: job).padding(.top, 14)
            footer(job).padding(.top, 16)
        }
        .padding(EdgeInsets(top: 20, leading: 20, bottom: 16, trailing: 20))
        .frame(width: 460)
        .background(shape.fill(Theme.Palette.canvas).shadow(color: Theme.Palette.floatingShadow, radius: 18, y: 12))
        .overlay(shape.strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5))
    }

    // MARK: Header

    private func header(_ job: DiskUsageTrashJob) -> some View {
        HStack(alignment: .top, spacing: 14) {
            DemoGlyph(symbol: headerSymbol(job), size: 44, tint: headerTint(job))
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 3) {
                Text(title(job))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(2)
                    .padding(.top, 1)
                Text(subtitle(job))
                    .font(.system(size: 12.5))
                    .lineSpacing(2)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func headerSymbol(_ job: DiskUsageTrashJob) -> String {
        switch job.phase {
        case .review, .running: "trash"
        case .finished: job.failures.isEmpty ? "checkmark" : "exclamationmark.triangle"
        }
    }

    private func headerTint(_ job: DiskUsageTrashJob) -> Color {
        switch job.phase {
        case .review, .running: Theme.Palette.textSecondary
        case .finished: job.failures.isEmpty ? Theme.Palette.success : Theme.Palette.warning
        }
    }

    private func title(_ job: DiskUsageTrashJob) -> String {
        switch job.phase {
        case .review:
            job.entries.count == 1
                ? String(localized: "Move “\(job.entries[0].node.name)” to the Trash?")
                : String(localized: "Move \(job.entries.count) items to the Trash?")
        case .running:
            job.isStopRequested ? String(localized: "Stopping…") : String(localized: "Moving to the Trash…")
        case .finished:
            job.failures.isEmpty
                ? String(localized: "Moved \(job.movedCount) item(s) to the Trash")
                : String(localized: "Finished with \(job.failures.count) problem(s)")
        }
    }

    private func subtitle(_ job: DiskUsageTrashJob) -> String {
        let total = DiskUsageStyle.bytes(job.totalBytes)
        let moved = DiskUsageStyle.bytes(job.movedBytes)
        switch job.phase {
        case .review:
            return String(localized: "This frees \(total). Items go to the Trash, so you can restore them until you empty it.")
        case .running:
            return String(localized: "Items are moved one at a time; sizes on the Disk Usage page shrink as each one goes.")
        case .finished:
            var parts = [String(localized: "\(moved) moved to the Trash. Empty the Trash to reclaim the space for good.")]
            if job.skippedCount > 0 {
                parts.append(String(localized: "\(job.skippedCount) item(s) were skipped because you stopped."))
            }
            return parts.joined(separator: " ")
        }
    }

    // MARK: Footer

    @ViewBuilder
    private func footer(_ job: DiskUsageTrashJob) -> some View {
        HStack(spacing: 8) {
            Text("\(job.entries.count) item(s) · \(DiskUsageStyle.bytes(job.totalBytes))")
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(Theme.Palette.textTertiary)
            Spacer(minLength: 0)
            switch job.phase {
            case .review:
                Button("Cancel") { model.cancelTrash() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button("Move to Trash") { Task { await model.runTrash() } }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
            case .running:
                Button("Stop") { model.cancelTrash() }
                    .buttonStyle(.secondary)
                    .disabled(job.isStopRequested)
                    .keyboardShortcut(.cancelAction)
                    .help(String(localized: "Finishes the item in progress and leaves the rest"))
            case .finished:
                Button("Open Trash") {
                    NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                }
                .buttonStyle(.secondary)
                Button("Done") { model.dismissTrash() }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// Overall bar: items handled and bytes moved so far.
private struct DiskUsageTrashProgress: View {
    let job: DiskUsageTrashJob

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DiskUsageMeter(share: job.fraction, tint: tint, height: 4)
                .animation(Theme.Motion.content, value: job.fraction)
            HStack {
                Text("\(job.processedCount) of \(job.entries.count)")
                    .contentTransition(.numericText())
                Spacer()
                Text("\(DiskUsageStyle.bytes(job.movedBytes)) of \(DiskUsageStyle.bytes(job.totalBytes))")
                    .contentTransition(.numericText())
            }
            .font(.system(size: 11.5).monospacedDigit())
            .foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    private var tint: Color {
        guard job.phase == .finished else { return Theme.Palette.brand }
        return job.failures.isEmpty ? Theme.Palette.success : Theme.Palette.warning
    }
}

/// The items in a `.card`, 34 pt lines: line icon, name over where it lives, size and status.
private struct DiskUsageTrashList: View {
    let job: DiskUsageTrashJob

    private static let maxHeight: CGFloat = 280

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(job.entries.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { DemoRowSeparator(leading: 46) }
                        DiskUsageTrashEntryRow(entry: entry).id(entry.id)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: min(Self.maxHeight, CGFloat(job.entries.count) * 41 + 8))
            .demoCard()
            .onChange(of: job.current?.id) { _, id in
                guard let id else { return }
                withAnimation(Theme.Motion.content) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }
}

private struct DiskUsageTrashEntryRow: View {
    let entry: DiskUsageTrashJob.Entry

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: entry.node.isFolder ? "folder" : "doc")
                .font(.system(size: 14, weight: .light))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 24, height: 24)
                .opacity(isDimmed ? 0.45 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.node.name)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .strikethrough(entry.status == .done, color: Theme.Palette.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(detailColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(DiskUsageStyle.bytes(entry.node.sizeInBytes))
                .font(.system(size: 12.5).monospacedDigit())
                .foregroundStyle(isDimmed ? Theme.Palette.textTertiary : Theme.Palette.textSecondary)
            statusView.frame(width: 16)
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(entry.status == .moving ? Theme.Palette.hoverFill : .clear)
        .animation(Theme.Motion.content, value: entry.status)
    }

    private var isDimmed: Bool { entry.status == .done || entry.status == .skipped }

    private var detail: String {
        switch entry.status {
        case .failed(let reason): reason
        case .skipped: String(localized: "Skipped")
        default: (entry.node.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        }
    }

    private var detailColor: Color {
        if case .failed = entry.status { return Theme.Palette.danger }
        return Theme.Palette.textTertiary
    }

    @ViewBuilder
    private var statusView: some View {
        switch entry.status {
        case .waiting:
            Circle().strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 1.5).frame(width: 12, height: 12)
        case .moving:
            ProgressView().controlSize(.mini)
        case .done:
            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.Palette.success)
                .transition(.scale.combined(with: .opacity))
        case .failed:
            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.Palette.danger)
        case .skipped:
            Image(systemName: "minus").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.Palette.textTertiary)
        }
    }
}
