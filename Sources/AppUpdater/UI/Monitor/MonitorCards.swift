import MonitorCore
import SwiftUI

/// Thin flat horizontal meter.
struct UsageBar: View {
    /// 0...1
    let fraction: Double
    let tint: Color
    var height: CGFloat = 5

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Theme.Palette.sunken)
            Capsule()
                .fill(tint)
                .scaleEffect(x: max(0.02, min(fraction, 1)), y: 1, anchor: .leading)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// App icon when the group has a bundle, otherwise a quiet monochrome glyph in a graphite well.
struct ProcessIcon: View {
    let image: NSImage?
    let kind: ProcessKind
    var size: CGFloat = 26

    var body: some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            Image(systemName: symbol)
                .font(.system(size: size * 0.46, weight: .regular))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: size * 0.86, height: size * 0.86)
                .background(shape.fill(Theme.Palette.sunken))
                .overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    private var symbol: String {
        switch kind {
        case .critical: "lock.shield"
        case .system: "gearshape.2"
        case .user: "terminal"
        }
    }
}

// MARK: - System page cards (docs/ideas/ui-redesign/pages/system.html)

/// `.meter`: icon + title, big value with a small unit, a segmented 5 pt bar and label/value rows.
struct SystemMeterColumn: View {
    struct Segment: Identifiable {
        let id: Int
        /// 0...1 of the bar.
        let fraction: Double
        let tint: Color
    }

    struct Row: Identifiable {
        let label: String
        let value: String
        var swatch: Color?
        /// Semantic colour with a leading dot (memory pressure).
        var statusTint: Color?
        var id: String { label }
    }

    let title: String
    let symbol: String
    let value: String
    let unit: String
    let segments: [Segment]
    let rows: [Row]
    var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: symbol).font(.system(size: 12.5)).foregroundStyle(Theme.Palette.brand)
                }
                .labelStyle(SystemTitleLabelStyle())
                .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                headline
            }
            bar.padding(.top, 10).padding(.bottom, 11)
            VStack(spacing: 5) { ForEach(rows) { row($0) } }
        }
        .padding(14)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var headline: some View {
        if isLoading {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.Palette.sunken).frame(width: 52, height: 22)
        } else {
            (Text(value).font(.system(size: 24, weight: .semibold).monospacedDigit())
                + Text(verbatim: unit == "%" ? unit : " \(unit)")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Palette.textSecondary))
                .tracking(-0.2)
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
        }
    }

    private var bar: some View {
        GeometryReader { proxy in
            HStack(spacing: 1.5) {
                ForEach(isLoading ? [] : segments) { segment in
                    Rectangle().fill(segment.tint)
                        .frame(width: max(0, proxy.size.width * CGFloat(min(max(segment.fraction, 0), 1)) - 1.5))
                }
            }
        }
        .frame(height: 5)
        .background(Theme.Palette.track)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }

    private func row(_ row: Row) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                if let swatch = row.swatch { RoundedRectangle(cornerRadius: 2).fill(swatch).frame(width: 8, height: 8) }
                Text(row.label)
            }
            .foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                if let tint = row.statusTint, !isLoading { Circle().fill(tint).frame(width: 6, height: 6) }
                Text(isLoading ? "—" : row.value)
            }
            .foregroundStyle(isLoading ? Theme.Palette.textPrimary : row.statusTint ?? Theme.Palette.textPrimary)
        }
        .font(.system(size: 12).monospacedDigit())
        .lineLimit(1)
    }
}

/// Icon then title, 6 pt apart (`.meter-h h3`).
struct SystemTitleLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) { configuration.icon; configuration.title }
    }
}

/// `.cores`: "3 of 10 busy", then performance and efficiency clusters as bottom-filled bars.
struct SystemCoresCard: View {
    let usage: [Double]
    let performanceCores: Int?
    let efficiencyCores: Int?
    var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(isLoading ? "—" : String(localized: "\(busyCount) of \(usage.count) busy"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Spacer(minLength: 8)
                if let split {
                    Text("\(split.performance) performance · \(split.efficiency) efficiency")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .lineLimit(1)
                }
            }
            groups
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .demoCard()
    }

    private var busyCount: Int { usage.filter { $0 > 0.2 }.count }

    /// Only when the counts add up to the cores reported.
    private var split: (performance: Int, efficiency: Int)? {
        guard let performanceCores, let efficiencyCores, performanceCores + efficiencyCores == usage.count else { return nil }
        return (performanceCores, efficiencyCores)
    }

    @ViewBuilder
    private var groups: some View {
        if let split {
            // `grid-template-columns: 6fr 4fr`: each cluster as wide as its share of the cores.
            GeometryReader { proxy in
                let available = max(0, proxy.size.width - 14)
                let share = CGFloat(split.performance) / CGFloat(max(1, split.performance + split.efficiency))
                HStack(alignment: .top, spacing: 14) {
                    cluster(Array(usage.prefix(split.performance)), title: String(localized: "Performance"),
                            range: "P1–P\(split.performance)")
                        .frame(width: available * share)
                    cluster(Array(usage.suffix(split.efficiency)), title: String(localized: "Efficiency"),
                            range: "E1–E\(split.efficiency)")
                        .frame(width: available * (1 - share))
                }
            }
            .frame(height: 84)
        } else {
            cluster(usage, title: String(localized: "Cores"), range: usage.isEmpty ? "" : "1–\(usage.count)")
        }
    }

    private func cluster(_ values: [Double], title: String, range: String) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in bar(value) }
            }
            .frame(height: 64)
            HStack {
                Text(title)
                Spacer(minLength: 4)
                Text(verbatim: range)
            }
            .font(.system(size: 10.5))
            .foregroundStyle(Theme.Palette.textTertiary)
            .lineLimit(1)
        }
    }

    private func bar(_ value: Double) -> some View {
        let tint = value >= 0.85 ? Theme.Palette.danger : value >= 0.6 ? Theme.Palette.warning : Theme.Palette.textTertiary
        return GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Theme.Palette.sunken)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(tint)
                    .frame(height: isLoading ? 0 : proxy.size.height * CGFloat(max(0.04, min(value, 1))))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .help(MonitorFormat.percent(value))
    }
}

/// `.batt`: level ring, state and three facts (remaining, cycles, health).
struct SystemBatteryCard: View {
    let battery: BatteryStats
    var isLoading = false

    var body: some View {
        HStack(spacing: 14) {
            ring
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(state).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                    Spacer(minLength: 6)
                    if let since = battery.powerSourceSince {
                        Label {
                            Text("Since \(since.formatted(date: .omitted, time: .shortened))")
                        } icon: {
                            Image(systemName: battery.isPluggedIn ? "powerplug" : "battery.75percent").font(.system(size: 11))
                        }
                        .labelStyle(SystemSinceLabelStyle())
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
                .lineLimit(1)
                HStack(alignment: .top) {
                    if let minutes = battery.minutesRemaining, minutes > 0 {
                        fact(battery.isCharging ? String(localized: "Until full") : String(localized: "Remaining"),
                             Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                        Spacer(minLength: 8)
                    }
                    if let cycles = battery.cycleCount {
                        fact(String(localized: "Cycles"), "\(cycles)")
                        Spacer(minLength: 8)
                    }
                    if let health = battery.health { fact(String(localized: "Health"), MonitorFormat.percent(health)) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .demoCard()
    }

    private var state: String {
        if battery.isCharging { return String(localized: "Charging") }
        return battery.isPluggedIn ? String(localized: "Plugged in") : String(localized: "On battery")
    }

    /// Neutral while healthy; colour only when low or charging.
    private var tint: Color {
        if battery.isCharging { return Theme.Palette.success }
        if battery.level < 0.2 { return Theme.Palette.danger }
        return battery.level < 0.4 ? Theme.Palette.warning : Theme.Palette.textSecondary
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Theme.Palette.track, lineWidth: 5)
            Circle()
                .trim(from: 0, to: isLoading ? 0 : CGFloat(min(max(battery.level, 0), 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(isLoading ? "—" : MonitorFormat.percent(battery.level))
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.Palette.textPrimary)
        }
        .padding(2.5)
        .frame(width: 56, height: 56)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(Theme.Palette.textPrimary)
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.Palette.textSecondary)
        }
        .lineLimit(1)
    }
}

/// `.batt-h span`: icon and text 4 pt apart.
private struct SystemSinceLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

/// `.meter-cell`: a 64 × 4 bar relative to the busiest row and the value, 44 pt wide.
struct SystemMeterCell: View {
    /// 0...1 of the bar.
    let fraction: Double
    let value: String
    var tint: Color = Theme.Palette.textSecondary

    var body: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Palette.track)
                Capsule().fill(tint).frame(width: 64 * CGFloat(min(max(fraction, 0), 1)))
            }
            .frame(width: 64, height: 4)
            Text(value).monospacedDigit().frame(width: 44, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
