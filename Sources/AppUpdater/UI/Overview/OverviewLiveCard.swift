import MonitorCore
import SwiftUI

/// Live: CPU, memory and network figures with sparklines, then the three busiest processes.
struct OverviewLiveCard: View {
    let model: MonitorModel

    private static let sparkSamples = 40
    /// A core counts as busy above this load.
    private static let busyCoreThreshold = 0.25

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OverviewSectionHeader(title: String(localized: "Live")) {
                HStack(spacing: 6) {
                    Circle().fill(Theme.Palette.success).frame(width: 6, height: 6)
                    OverviewMetaText(text: String(localized: "Every 2 seconds"))
                }
            }
            VStack(spacing: 0) {
                stats
                Rectangle().fill(OverviewStyle.separator).frame(height: 0.5)
                OverviewProcessList(model: model)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overviewCard()
        }
    }

    private var stats: some View {
        let snapshot = model.snapshot
        return HStack(spacing: 0) {
            stat(
                label: String(localized: "CPU"), value: snapshot.map { MonitorFormat.percent($0.cpuUsage) } ?? "—", unit: "",
                detail: coresLine(snapshot), values: model.cpuHistory.values, maximum: nil
            )
            divider
            stat(
                label: String(localized: "Memory"), value: snapshot.map { Self.gigabytes($0.memory.usedBytes) } ?? "—",
                unit: snapshot.map { "/ \(MonitorFormat.bytes($0.memory.totalBytes))" } ?? "",
                detail: pressureLine(snapshot?.memory.pressure), values: model.memoryHistory.values, maximum: 1
            )
            divider
            stat(
                label: String(localized: "Network"),
                value: snapshot.map { MonitorFormat.rate($0.network.bytesInPerSecond) } ?? "—", unit: "↓",
                detail: snapshot.map { "\(MonitorFormat.rate($0.network.bytesOutPerSecond)) ↑" } ?? "",
                values: model.networkInHistory.values, maximum: nil
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var divider: some View {
        Rectangle().fill(OverviewStyle.separator).frame(width: 0.5)
    }

    private func stat(
        label: String, value: String, unit: String, detail: String, values: [Double], maximum: Double?
    ) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
            (Text(value).font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                + Text(verbatim: unit.isEmpty ? "" : " " + unit)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Palette.textSecondary))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail).font(.system(size: 11.5)).foregroundStyle(OverviewStyle.label3).lineLimit(1)
            Sparkline(values: Array(values.suffix(Self.sparkSamples)), maximum: maximum, showsBaseline: true)
                .frame(height: 22)
                .padding(.top, 8)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func coresLine(_ snapshot: SystemSnapshot?) -> String {
        guard let cores = snapshot?.perCoreUsage, !cores.isEmpty else { return "" }
        let busy = cores.count { $0 >= Self.busyCoreThreshold }
        return String(localized: "\(busy) of \(cores.count) cores busy")
    }

    private func pressureLine(_ pressure: MemoryPressure?) -> String {
        switch pressure {
        case .normal?: String(localized: "Pressure normal")
        case .warning?: String(localized: "Pressure elevated")
        case .critical?: String(localized: "Pressure high")
        case nil: ""
        }
    }

    /// "11.2" (GB, the unit follows the total).
    private static func gigabytes(_ bytes: UInt64) -> String {
        (Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(1)))
    }
}

/// The three process groups using the most CPU right now.
private struct OverviewProcessList: View {
    let model: MonitorModel

    private static let limit = 3

    var body: some View {
        let top = model.topGroups(Self.limit)
        let scale = max(20, (top.first?.cpuPercent ?? 0) * 2)
        VStack(spacing: 0) {
            row(icon: AnyView(Color.clear), name: String(localized: "Top processes"), cpu: String(localized: "CPU"),
                fraction: nil, memory: String(localized: "Memory"), isHeader: true)
                .frame(height: 26)
            if top.isEmpty {
                Text(model.hasProcessSample ? String(localized: "No processes reported.") : String(localized: "Reading processes…"))
                    .font(.system(size: 12))
                    .foregroundStyle(OverviewStyle.label3)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            ForEach(top) { group in
                row(icon: icon(for: group), name: group.name, cpu: MonitorFormat.cpu(group.cpuPercent),
                    fraction: group.cpuPercent / scale, memory: MonitorFormat.bytes(group.memoryBytes), isHeader: false)
                    .frame(height: 32)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private func icon(for group: ProcessGroup) -> AnyView {
        if let image = model.icon(for: group) { return AnyView(OverviewAppIcon(image: image, size: 20)) }
        return AnyView(OverviewGlyph(symbol: "macwindow", size: 20))
    }

    private func row(
        icon: AnyView, name: String, cpu: String, fraction: Double?, memory: String, isHeader: Bool
    ) -> some View {
        HStack(spacing: 10) {
            icon.frame(width: 20, height: 20)
            Text(name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(isHeader ? OverviewStyle.label3 : Theme.Palette.textPrimary)
            HStack(spacing: 8) {
                if let fraction { bar(fraction) }
                Text(cpu).frame(width: 38, alignment: .trailing)
            }
            .frame(width: 92, alignment: .trailing)
            Text(memory).lineLimit(1).frame(width: 60, alignment: .trailing)
        }
        .font(.system(size: isHeader ? 11 : 12, weight: isHeader ? .medium : .regular))
        .foregroundStyle(isHeader ? OverviewStyle.label3 : Theme.Palette.textSecondary)
        .padding(.horizontal, 16)
    }

    private func bar(_ fraction: Double) -> some View {
        Capsule().fill(OverviewStyle.track)
            .frame(width: 44, height: 4)
            .overlay(alignment: .leading) {
                Capsule().fill(Theme.Palette.textSecondary).frame(width: 44 * min(1, max(0.04, fraction)), height: 4)
            }
    }
}
