import MaintenanceCore
import SwiftUI

/// Startup disk split into what is known: apps (Insights), safe-to-remove junk (Cleanup) and the rest.
struct OverviewStorage {
    let volume: VolumeCapacity
    let reclaimable: OverviewReclaimable?
    let segments: [OverviewSegment]

    var usedBytes: Int64 { max(0, volume.totalBytes - volume.availableBytes) }

    init(volume: VolumeCapacity, applicationsBytes: Int64?, reclaimable: OverviewReclaimable?) {
        self.volume = volume
        self.reclaimable = reclaimable
        let used = max(0, volume.totalBytes - volume.availableBytes)
        let apps = min(applicationsBytes ?? 0, used)
        let junk = min(reclaimable?.totalBytes ?? 0, used - apps)
        var parts: [OverviewSegment] = []
        if apps > 0 {
            parts.append(OverviewSegment(
                id: "apps", title: String(localized: "Applications"), bytes: apps, color: OverviewStyle.ramp[1]
            ))
        }
        parts.append(OverviewSegment(
            id: "other", title: String(localized: "System & Data"), bytes: used - apps - junk, color: OverviewStyle.ramp[3]
        ))
        if junk > 0 {
            parts.append(OverviewSegment(
                id: "junk", title: String(localized: "Reclaimable"), bytes: junk,
                color: Theme.Palette.brand, isHighlighted: true
            ))
        }
        segments = parts
    }

    /// Legend entries: the used segments plus free space.
    var legend: [OverviewSegment] {
        segments + [OverviewSegment(
            id: "free", title: String(localized: "Available"), bytes: volume.availableBytes, color: OverviewStyle.track
        )]
    }
}

/// Storage card: volume usage bar with legend, then what Cleanup can remove (or an offer to scan).
struct OverviewStorageCard: View {
    let storage: OverviewStorage?
    let cleanupModel: CleanupModel
    let onNavigate: (SidebarItem) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .topLeading), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OverviewSectionHeader(title: String(localized: "Storage")) {
                OverviewLink(title: String(localized: "Disk Usage")) { onNavigate(.diskUsage) }
            }
            VStack(alignment: .leading, spacing: 0) {
                if let storage { usage(storage) }
                Spacer(minLength: 0)
                reclaimRow
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overviewCard()
        }
    }

    private func usage(_ storage: OverviewStorage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(storage.volume.name).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
                Spacer()
                Text(OverviewFormat.bytes(storage.usedBytes)).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
                    + Text(" ") + Text("used of \(OverviewFormat.bytes(storage.volume.totalBytes))")
                StorageSpaceInfoButton()
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.bottom, 8)
            SegmentedCapacityBar(segments: storage.segments, total: storage.volume.totalBytes, height: 14, radius: 4)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(storage.legend) { legendItem($0) }
            }
            .padding(.top, 14)
            .padding(.bottom, 16)
        }
        .padding([.top, .horizontal], 16)
    }

    private func legendItem(_ segment: OverviewSegment) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            RoundedRectangle(cornerRadius: 2).fill(segment.color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(segment.title)
                    .font(.system(size: 12, weight: segment.isHighlighted ? .medium : .regular))
                    .foregroundStyle(segment.isHighlighted ? Theme.Palette.brand : Theme.Palette.textPrimary)
                Text(OverviewFormat.bytes(segment.bytes))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .lineLimit(1)
        }
    }

    // MARK: Reclaim

    private var reclaimRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(reclaimTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(reclaimDetail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            reclaimAction
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .overlay(alignment: .top) { Rectangle().fill(OverviewStyle.separator).frame(height: 0.5) }
    }

    private var reclaimable: OverviewReclaimable? { OverviewReclaimable(report: cleanupModel.report) }

    private var reclaimTitle: String {
        if cleanupModel.isScanning { return String(localized: "Looking for reclaimable space…") }
        guard let reclaimable else { return String(localized: "Scan for reclaimable space") }
        if reclaimable.totalBytes == 0 { return String(localized: "Nothing to clean up") }
        return String(localized: "\(OverviewFormat.bytes(reclaimable.totalBytes)) can go")
    }

    private var reclaimDetail: String {
        guard let reclaimable, reclaimable.totalBytes > 0 else {
            return String(localized: "Caches, logs and old installers you can safely remove")
        }
        return reclaimable.breakdown
    }

    @ViewBuilder
    private var reclaimAction: some View {
        if cleanupModel.isScanning {
            ProgressView().controlSize(.small)
        } else if reclaimable == nil {
            Button(String(localized: "Scan")) { cleanupModel.startScan() }.buttonStyle(.secondary)
        } else {
            Button(String(localized: "Review…")) { onNavigate(.cleanup) }.buttonStyle(.secondary)
        }
    }
}
