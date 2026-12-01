import MonitorCore
import SwiftUI

/// Column widths for the System page's small usage tables (top consumers, usage history).
enum MonitorTableMetrics {
    static let rowInset: CGFloat = Theme.Spacing.l
    static let icon: CGFloat = 24
    static let cpu: CGFloat = 64
    static let memory: CGFloat = 76
    static let bar: CGFloat = 120
    static let dividerInset: CGFloat = rowInset + icon + Theme.Spacing.m
}

/// 13pt semibold card title with a quiet secondary detail after it.
struct MonitorCardTitle<Trailing: View>: View {
    let title: String
    var detail: String?
    var symbol: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            if let detail {
                HStack(spacing: 3) {
                    if let symbol { Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold)) }
                    Text(detail)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
            }
            Spacer(minLength: Theme.Spacing.s)
            trailing
        }
    }
}

extension MonitorCardTitle where Trailing == EmptyView {
    init(title: String, detail: String? = nil, symbol: String? = nil) {
        self.init(title: title, detail: detail, symbol: symbol) { EmptyView() }
    }
}

/// 28pt column header row: name · CPU · memory, 11pt medium tertiary, hairline under it.
struct MonitorTableHeader: View {
    let first: String
    var cpuTitle = String(localized: "CPU")
    var memoryTitle = String(localized: "Memory")

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Text(first).frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: MonitorTableMetrics.bar, height: 1)
            Text(cpuTitle).frame(width: MonitorTableMetrics.cpu, alignment: .trailing)
            Text(memoryTitle).frame(width: MonitorTableMetrics.memory, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.Palette.textTertiary)
        .lineLimit(1)
        .padding(.horizontal, MonitorTableMetrics.rowInset)
        .frame(height: 28)
        .overlay(alignment: .top) { GlassDivider() }
        .overlay(alignment: .bottom) { GlassDivider() }
    }
}

/// Compact single-line usage row: icon, name, relative bar, CPU and memory right-aligned.
struct MonitorUsageRow: View {
    let icon: NSImage?
    let kind: ProcessKind
    let name: String
    /// Bar length relative to the table's busiest row, 0...1.
    let fraction: Double
    let cpuPercent: Double
    let memoryBytes: UInt64
    var cpuHelp: String?
    var memoryHelp: String?

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            ProcessIcon(image: icon, kind: kind, size: MonitorTableMetrics.icon)
            Text(name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            UsageBar(fraction: fraction, tint: cpuTint(min(1, cpuPercent / 100)), height: 4)
                .frame(width: MonitorTableMetrics.bar)
            Text(MonitorFormat.cpu(cpuPercent))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(width: MonitorTableMetrics.cpu, alignment: .trailing)
                .help(cpuHelp ?? "")
            Text(MonitorFormat.bytes(memoryBytes))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: MonitorTableMetrics.memory, alignment: .trailing)
                .help(memoryHelp ?? "")
        }
        .padding(.horizontal, MonitorTableMetrics.rowInset)
        .frame(height: 38)
        .accessibilityElement(children: .combine)
    }
}
