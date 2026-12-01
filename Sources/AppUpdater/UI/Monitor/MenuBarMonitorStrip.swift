import SwiftUI

/// Compact live CPU / memory / network strip in the menu bar popover.
/// Neutral by default; a sparkline turns amber or red only when the value means something.
struct MenuBarMonitorStrip: View {
    let model: MonitorModel

    var body: some View {
        let snapshot = model.snapshot
        HStack(spacing: 0) {
            metric(
                title: String(localized: "CPU"),
                value: MonitorFormat.percent(snapshot?.cpuUsage ?? 0),
                history: model.cpuHistory.values,
                tint: cpuTint(snapshot?.cpuUsage ?? 0),
                maxValue: 1
            )
            separator
            metric(
                title: String(localized: "Memory"),
                value: MonitorFormat.percent(model.memoryHistory.latest ?? 0),
                history: model.memoryHistory.values,
                tint: snapshot?.memory.pressure.tint ?? Theme.Palette.brandTertiary,
                maxValue: 1
            )
            separator
            network(inRate: snapshot?.network.bytesInPerSecond ?? 0, outRate: snapshot?.network.bytesOutPerSecond ?? 0)
        }
        .padding(.vertical, Theme.Spacing.s)
        .padding(.horizontal, Theme.Spacing.m)
        .frame(maxWidth: .infinity)
        .surface(.raised, radius: Theme.Radius.l)
        .monitorObservation(model, demand: .system)
    }

    private var separator: some View {
        Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5, height: 26)
            .padding(.horizontal, Theme.Spacing.s + 2)
    }

    private func metric(title: String, value: String, history: [Double], tint: Color, maxValue: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.Palette.textTertiary)
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            GlowAreaChart(series: [ChartSeries(id: title, values: Array(history.suffix(40)), tint: tint)],
                          capacity: 40, maxValue: maxValue)
                .frame(height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func network(inRate: Double, outRate: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            rate(symbol: "arrow.down", value: inRate)
            rate(symbol: "arrow.up", value: outRate)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Network"))
    }

    private func rate(symbol: String, value: Double) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Theme.Palette.textTertiary)
            Text(MonitorFormat.rate(value))
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
        }
    }
}
