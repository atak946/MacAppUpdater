import AppUpdaterCore
import MaintenanceCore
import MonitorCore
import SwiftUI

/// Health: four compact tiles, each a small visualization over a figure and one status line.
struct OverviewHealthRow: View {
    let viewModel: UpdatesViewModel
    let securityModel: SecurityModel
    let monitorModel: MonitorModel
    let storage: OverviewStorage?
    let onNavigate: (SidebarItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OverviewSectionHeader(title: String(localized: "Health")) {
                OverviewMetaText(text: systemLine)
            }
            HStack(spacing: 12) {
                OverviewUpdatesTile(viewModel: viewModel) { onNavigate(.updates) }
                OverviewSecurityTile(model: securityModel) { onNavigate(.security) }
                OverviewStorageTile(storage: storage) { onNavigate(.diskUsage) }
                OverviewPerformanceTile(model: monitorModel) { onNavigate(.system) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Macintosh HD · macOS 15.1.1"
    private var systemLine: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let version = os.patchVersion > 0
            ? "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)" : "\(os.majorVersion).\(os.minorVersion)"
        let system = String(localized: "macOS \(version)")
        return [storage?.volume.name, system].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Tile chrome

/// Status line under a tile's figure: a dot and short text, coloured only when it means something.
struct OverviewTileStatus {
    enum Tone { case neutral, danger, warning, success, accent }
    let text: String
    var tone: Tone = .neutral
}

private struct OverviewTile<Visual: View>: View {
    let title: String
    let symbol: String
    let value: String
    let unit: String
    let status: OverviewTileStatus
    let action: () -> Void
    @ViewBuilder var visual: Visual

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                header
                visual.frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44, alignment: .leading)
                (Text(value).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                    + Text(verbatim: " ") + Text(unit).font(.system(size: 12.5)).foregroundStyle(Theme.Palette.textSecondary))
                    .lineLimit(1)
                statusLine.padding(.top, 3)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isHovered ? OverviewStyle.hover : .clear)
            .overviewCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.Palette.brand)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(OverviewStyle.label3)
                .opacity(isHovered ? 1 : 0)
        }
    }

    private var statusLine: some View {
        HStack(spacing: 5) {
            Circle().fill(dotColor).frame(width: 6, height: 6)
            Text(status.text).lineLimit(1)
        }
        .font(.system(size: 11.5, weight: status.tone == .danger || status.tone == .warning ? .medium : .regular))
        .foregroundStyle(textColor)
    }

    private var dotColor: Color {
        switch status.tone {
        case .neutral: Theme.Palette.textSecondary
        case .danger: Theme.Palette.danger
        case .warning: Theme.Palette.warning
        case .success: Theme.Palette.success
        case .accent: Theme.Palette.brand
        }
    }

    private var textColor: Color {
        switch status.tone {
        case .neutral, .success: Theme.Palette.textSecondary
        default: dotColor
        }
    }
}

// MARK: - Tiles

private struct OverviewUpdatesTile: View {
    let viewModel: UpdatesViewModel
    let action: () -> Void

    private static let iconLimit = 6

    var body: some View {
        let pending = viewModel.pendingUpdates
        OverviewTile(
            title: String(localized: "Updates"), symbol: "arrow.down.circle",
            value: pending.isEmpty ? String(localized: "Up to date") : String(localized: "\(pending.count) ready"),
            unit: size(pending).map { "· \($0)" } ?? "", status: status(pending), action: action
        ) {
            HStack(spacing: -6) {
                ForEach(pending.prefix(Self.iconLimit)) { update in
                    OverviewAppIcon(image: viewModel.icon(for: update.app), size: 30)
                        .shadow(color: .black.opacity(0.2), radius: 0.5, y: 0.5)
                }
                if pending.count > Self.iconLimit {
                    Text(verbatim: "+\(pending.count - Self.iconLimit)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(Capsule().fill(OverviewStyle.sunken))
                        .padding(.leading, 12)
                }
            }
            .padding(.leading, -2)
        }
    }

    private func size(_ updates: [AvailableUpdate]) -> String? {
        let sizes = updates.compactMap { viewModel.downloadSizes[$0.id] }
        return sizes.isEmpty ? nil : DownloadStatus.bytes(sizes.reduce(0, +))
    }

    private func status(_ updates: [AvailableUpdate]) -> OverviewTileStatus {
        let security = updates.count { $0.securityInfo != nil }
        switch security {
        case 0:
            return OverviewTileStatus(text: String(localized: "No security fixes pending"), tone: .success)
        case 1:
            return OverviewTileStatus(text: String(localized: "1 security fix"), tone: .danger)
        default:
            return OverviewTileStatus(text: String(localized: "\(security) security fixes"), tone: .danger)
        }
    }
}

private struct OverviewSecurityTile: View {
    let model: SecurityModel
    let action: () -> Void

    var body: some View {
        let results = model.report?.results ?? []
        let passing = results.count { $0.isSecure == true }
        OverviewTile(
            title: String(localized: "Security"), symbol: "shield",
            value: results.isEmpty ? "—" : String(localized: "\(passing) of \(results.count)"),
            unit: String(localized: "checks pass"), status: status(results), action: action
        ) {
            HStack(spacing: 4) {
                ForEach(results) { result in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(color(for: result))
                        .frame(height: 14)
                        .help(result.kind.title)
                }
            }
        }
    }

    private func color(for result: SecurityCheckResult) -> Color {
        switch result.isSecure {
        case true?: Theme.Palette.success.opacity(0.7)
        case false?: Theme.Palette.warning
        case nil: OverviewStyle.track
        }
    }

    private func status(_ results: [SecurityCheckResult]) -> OverviewTileStatus {
        if results.isEmpty {
            return OverviewTileStatus(text: model.isChecking ? String(localized: "Checking…") : String(localized: "Not checked yet"))
        }
        guard let worst = results.filter({ $0.isSecure == false }).max(by: { $0.severity < $1.severity }) else {
            return OverviewTileStatus(text: String(localized: "All protections on"), tone: .success)
        }
        let name = worst.kind.title
        let text = worst.kind.isSafeWhenOff ? String(localized: "\(name) is on") : String(localized: "\(name) is off")
        return OverviewTileStatus(text: text, tone: .warning)
    }
}

private struct OverviewStorageTile: View {
    let storage: OverviewStorage?
    let action: () -> Void

    var body: some View {
        OverviewTile(
            title: String(localized: "Storage"), symbol: "internaldrive",
            value: storage.map { OverviewFormat.bytes($0.volume.availableBytes) } ?? "—",
            unit: storage.map { String(localized: "free of \(OverviewFormat.bytes($0.volume.totalBytes))") } ?? "",
            status: status, action: action
        ) {
            if let storage {
                SegmentedCapacityBar(segments: storage.segments, total: storage.volume.totalBytes)
            }
        }
    }

    private var status: OverviewTileStatus {
        guard let reclaimable = storage?.reclaimable else {
            return OverviewTileStatus(text: String(localized: "Not scanned for junk yet"))
        }
        return OverviewTileStatus(
            text: String(localized: "\(OverviewFormat.bytes(reclaimable.totalBytes)) reclaimable"), tone: .accent
        )
    }
}

private struct OverviewPerformanceTile: View {
    let model: MonitorModel
    let action: () -> Void

    var body: some View {
        let snapshot = model.snapshot
        OverviewTile(
            title: String(localized: "Performance"), symbol: "cpu",
            value: snapshot.map { MonitorFormat.percent($0.cpuUsage) } ?? "—",
            unit: snapshot.map { String(localized: "CPU · \(MonitorFormat.bytes($0.memory.usedBytes)) used") } ?? "",
            status: status(snapshot?.memory.pressure), action: action
        ) {
            Grid(horizontalSpacing: 6, verticalSpacing: 4) {
                sparkRow(String(localized: "CPU"), values: model.cpuHistory.values, maximum: nil)
                sparkRow(String(localized: "MEM"), values: model.memoryHistory.values, maximum: 1)
            }
        }
    }

    private func sparkRow(_ label: String, values: [Double], maximum: Double?) -> some View {
        GridRow {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(OverviewStyle.label3)
                .frame(width: 26, alignment: .leading)
            Sparkline(values: Array(values.suffix(40)), maximum: maximum.map { $0 } ?? max(0.4, values.max() ?? 0))
                .frame(height: 14)
        }
    }

    private func status(_ pressure: MemoryPressure?) -> OverviewTileStatus {
        switch pressure {
        case .warning?: OverviewTileStatus(text: String(localized: "Memory pressure elevated"), tone: .warning)
        case .critical?: OverviewTileStatus(text: String(localized: "Memory pressure high"), tone: .danger)
        case .normal?: OverviewTileStatus(text: String(localized: "Memory pressure normal"), tone: .success)
        case nil: OverviewTileStatus(text: String(localized: "Reading…"))
        }
    }
}
