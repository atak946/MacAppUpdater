import MaintenanceCore
import SwiftUI

/// An ⓘ button that explains the storage numbers: total, used, available vs. free, and the
/// purgeable space in between. Reads the volume when the popover opens.
struct StorageSpaceInfoButton: View {
    @State private var isPresented = false

    var body: some View {
        Button { isPresented.toggle() } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .buttonStyle(.borderless)
        .help("About these numbers")
        .accessibilityLabel(Text("About these numbers"))
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            StorageSpaceInfoPopover()
        }
    }
}

private struct StorageSpaceInfoPopover: View {
    private enum Phase {
        case loading
        case loaded(VolumeSpaceDetails)
        case unavailable
    }

    @State private var phase: Phase = .loading

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("About Storage")
                .font(.system(size: 13, weight: .semibold))
            switch phase {
            case .loading:
                ProgressView().controlSize(.small)
            case .loaded(let details):
                figures(details)
            case .unavailable:
                Text("The startup disk could not be read.")
                    .foregroundStyle(.secondary)
            }
            Text("Available includes purgeable space: iCloud files stored only on this Mac to save space, caches and Time Machine local snapshots. macOS removes it on its own when an app needs room, so free space can look smaller than available space.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12))
        .padding(14)
        .frame(width: 320, alignment: .leading)
        .task { await load() }
    }

    private func figures(_ details: VolumeSpaceDetails) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            row(String(localized: "Total"), details.totalBytes)
            row(String(localized: "Used"), details.usedBytes)
            row(String(localized: "Available"), details.availableBytes)
            row(String(localized: "Free now"), details.freeBytes)
            row(String(localized: "Purgeable"), details.purgeableBytes)
            if let count = details.localSnapshotCount {
                GridRow {
                    Text("Local snapshots").foregroundStyle(.secondary)
                    Text(verbatim: count.formatted()).monospacedDigit()
                }
            }
        }
    }

    private func row(_ title: String, _ bytes: Int64) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(OverviewFormat.bytes(bytes)).monospacedDigit()
        }
    }

    private func load() async {
        let details = await Task.detached(priority: .userInitiated) {
            await VolumeSpaceDetails.read()
        }.value
        phase = details.map(Phase.loaded) ?? .unavailable
    }
}
