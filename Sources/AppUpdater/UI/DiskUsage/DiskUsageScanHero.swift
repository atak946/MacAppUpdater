import MaintenanceCore
import SwiftUI

/// Start and scanning states of Disk Usage: the page title with one sentence and the actions, then
/// (while scanning) a progress bar with counters and the largest top-level folders filling in.
/// Every text slot has a fixed size, so the layout never moves while the numbers tick.
struct DiskUsageScanHero: View {
    enum Phase: Equatable {
        case idle
        case scanning(DiskUsageScanProgress?)
    }

    let phase: Phase
    /// Name of the folder being (or about to be) scanned.
    let rootName: String
    let onScanHome: () -> Void
    let onChooseFolder: () -> Void
    let onCancel: () -> Void

    private var progress: DiskUsageScanProgress? {
        if case .scanning(let progress) = phase { return progress }
        return nil
    }

    private var isScanning: Bool { phase != .idle }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            header
            if isScanning {
                progressCard
                DiskUsageLiveFolders(progress: progress)
            } else {
                EmptyStateView(
                    symbol: "chart.pie",
                    title: String(localized: "Find what fills your disk"),
                    message: String(localized: "Scan your home folder, or choose any folder, to see its size broken down by subfolder.")
                )
                .frame(minHeight: 260)
                .surface(.raised)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom, spacing: Theme.Spacing.l) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text("Disk Usage")
                    .font(Theme.Typography.display)
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(isScanning
                     ? String(localized: "Measuring \(rootName)…")
                     : String(localized: "See which folders and files take up the most space on your Mac."))
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Theme.Spacing.l)
            actions
        }
    }

    @ViewBuilder
    private var actions: some View {
        if isScanning {
            Button("Stop", action: onCancel)
                .buttonStyle(.secondary)
                .keyboardShortcut(.cancelAction)
        } else {
            HStack(spacing: Theme.Spacing.s) {
                Button("Choose Folder…", action: onChooseFolder)
                    .buttonStyle(.secondary)
                Button(action: onScanHome) {
                    Label("Scan Home Folder", systemImage: "house")
                }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: Progress

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            DiskUsageMeter(share: progress?.fractionCompleted ?? 0, tint: DiskUsageStyle.tint)
                .animation(Theme.Motion.content, value: progress?.foldersDone)
            HStack(spacing: Theme.Spacing.l) {
                counter(progress?.itemsScanned.formatted() ?? "—", label: String(localized: "items"))
                counter(progress.map { DiskUsageStyle.bytes($0.bytesScanned) } ?? "—", label: String(localized: "found"))
                counter(progress.map { "\($0.foldersDone)/\($0.foldersTotal)" } ?? "—", label: String(localized: "folders"))
                Spacer(minLength: 0)
            }
        }
        .padding(Theme.Spacing.l)
        .surface(.raised)
    }

    private func counter(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .frame(width: 120, alignment: .leading)
    }
}

// MARK: - Live folders

/// The largest finished top-level folders while the scan runs. A fixed number of row slots
/// keeps the card's height constant; empty slots are placeholders.
private struct DiskUsageLiveFolders: View {
    let progress: DiskUsageScanProgress?

    private static let slots = 8
    private static let rowHeight: CGFloat = 32

    var body: some View {
        let folders = progress?.finishedFolders ?? []
        let largest = max(folders.first?.sizeInBytes ?? 1, 1)
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text("Largest so far")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .padding(.horizontal, DiskUsageStyle.rowLeading)
            VStack(spacing: 0) {
                ForEach(0..<Self.slots, id: \.self) { index in
                    if index > 0 { GlassDivider(leadingInset: DiskUsageStyle.rowLeading) }
                    slot(index < folders.count ? folders[index] : nil, largest: largest)
                        .frame(height: Self.rowHeight)
                        .padding(.horizontal, DiskUsageStyle.rowLeading)
                }
            }
            .surface(.raised)
        }
        .animation(Theme.Motion.content, value: folders)
    }

    @ViewBuilder
    private func slot(_ folder: DiskUsageScanProgress.Folder?, largest: Int64) -> some View {
        if let folder {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: "folder")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textTertiary)
                Text(folder.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                DiskUsageMeter(share: Double(folder.sizeInBytes) / Double(largest))
                    .frame(width: 200)
                Text(DiskUsageStyle.bytes(folder.sizeInBytes))
                    .font(.system(size: 12.5).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: 80, alignment: .trailing)
            }
            .transition(.opacity)
        } else {
            HStack {
                Capsule().fill(Theme.Palette.track).frame(width: 140, height: 8)
                Spacer()
            }
        }
    }
}
