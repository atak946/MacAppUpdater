import SwiftUI

/// One line of an area chart.
struct ChartSeries: Identifiable, Equatable {
    let id: String
    let values: [Double]
    let tint: Color
    /// Whether the area under the line gets a faint flat fill. Secondary series stay line-only.
    var isFilled = true
}

/// Axis-free area chart: a calm line over a faint flat fill, newest sample on the right.
/// Drawn with a single `Canvas` instead of Swift Charts: Charts re-laid out and redrew every mark on each
/// sample, which was most of the monitor page's CPU. Equatable so parent refreshes with unchanged data skip it.
/// The name predates the flat restyle and is kept for the call sites.
struct GlowAreaChart: View, Equatable {
    let series: [ChartSeries]
    /// Slots across the x axis; short histories stay right-aligned.
    var capacity = MonitorModel.historyCapacity
    /// Nil scales to the largest value (with headroom).
    var maxValue: Double?

    /// Faint baseline grid lines standing in for axes.
    private static let gridLines = 3
    private static let gridColor = Theme.Palette.hairline
    private static let fillOpacity = 0.10
    private static let lineStyle = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)

    var body: some View {
        Canvas { context, size in
            drawGrid(in: &context, size: size)
            let top = yMax
            for line in series where line.values.count > 1 {
                let points = AreaChartGeometry.points(values: line.values, capacity: capacity, yMax: top, in: size)
                let curve = AreaChartGeometry.monotonePath(through: points)
                if line.isFilled {
                    let area = AreaChartGeometry.areaPath(line: curve, from: points, baseline: size.height)
                    context.fill(Path(area), with: .color(line.tint.opacity(Self.fillOpacity)))
                }
                context.stroke(Path(curve), with: .color(line.tint), style: Self.lineStyle)
            }
        }
        .accessibilityHidden(true)
    }

    /// Evenly spaced 0.5pt lines, the last one on the baseline.
    private func drawGrid(in context: inout GraphicsContext, size: CGSize) {
        let gap = size.height / CGFloat(Self.gridLines)
        for index in 1...Self.gridLines {
            let y = min(CGFloat(index) * gap, size.height - 0.5)
            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)), with: .color(Self.gridColor))
        }
    }

    private var yMax: Double {
        if let maxValue { return maxValue }
        let peak = series.flatMap(\.values).max() ?? 0
        return max(peak * 1.2, 1)
    }
}

// MARK: - System page (docs/ideas/ui-redesign/pages/system.html)

/// `.chart-card`: 13 pt title over the live value, legend on the right, a 92 pt plot and a time axis.
struct SystemChartLegendEntry: Identifiable {
    let title: String
    let value: String
    let tint: Color
    var id: String { title }
}

struct SystemChartCard<Chart: View>: View {
    let title: String
    let value: String
    let legend: [SystemChartLegendEntry]
    let axis: [String]
    @ViewBuilder var chart: Chart

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                    Text(value)
                        .font(.system(size: 20, weight: .semibold).monospacedDigit())
                        .tracking(-0.3)
                        .foregroundStyle(Theme.Palette.textPrimary)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    ForEach(legend) { entry in legendRow(entry) }
                }
                .padding(.top, 2)
            }
            chart.frame(height: 92).padding(.top, 12)
            HStack {
                ForEach(Array(axis.enumerated()), id: \.offset) { index, label in
                    if index > 0 { Spacer(minLength: 4) }
                    Text(label)
                }
            }
            .font(.system(size: 10.5))
            .foregroundStyle(Theme.Palette.textTertiary)
            .padding(.top, 5)
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 10, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .demoCard()
    }

    private func legendRow(_ entry: SystemChartLegendEntry) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1).fill(entry.tint).frame(width: 10, height: 2)
            Text(entry.title).foregroundStyle(Theme.Palette.textSecondary)
            Text(entry.value)
                .fontWeight(.medium)
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(minWidth: 62, alignment: .trailing)
        }
        .font(.system(size: 11.5).monospacedDigit())
    }
}

/// `.plot`: two series over the last two minutes (60 samples, newest on the right): the primary as an
/// accent line over a faint fill, the secondary as a quiet line. Grid at top, middle and bottom with
/// labels on the right; hovering shows a crosshair and the values at that moment.
struct SystemLiveChart: View {
    enum Kind { case cpu, network }

    let kind: Kind
    let primary: [Double]
    let secondary: [Double]
    let maxValue: Double

    static let slots = 60
    static let sampleSeconds = 2

    @State private var hoverX: CGFloat?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topTrailing) {
                Canvas { context, size in draw(in: &context, size: size) }
                axisLabels(height: size.height)
                if let hoverX, let slot = slot(at: hoverX, width: size.width) {
                    hoverOverlay(slot: slot, size: size)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hoverX = point.x
                case .ended: hoverX = nil
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var primaryValues: [Double] { Array(primary.suffix(Self.slots)) }
    private var secondaryValues: [Double] { Array(secondary.suffix(Self.slots)) }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        for y in [0.5, size.height / 2, size.height - 0.5] {
            context.fill(Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(Theme.Palette.hairline))
        }
        let second = points(secondaryValues, size: size)
        if second.count > 1 {
            context.stroke(polyline(second), with: .color(Theme.Palette.textTertiary),
                           style: StrokeStyle(lineWidth: 1.25, lineJoin: .round))
        }
        let first = points(primaryValues, size: size)
        guard first.count > 1, let start = first.first, let end = first.last else { return }
        var area = polyline(first)
        area.addLine(to: CGPoint(x: end.x, y: size.height))
        area.addLine(to: CGPoint(x: start.x, y: size.height))
        area.closeSubpath()
        context.fill(area, with: .color(Theme.Palette.brand.opacity(colorScheme == .dark ? 0.14 : 0.1)))
        context.stroke(polyline(first), with: .color(Theme.Palette.brand),
                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
    }

    private func points(_ values: [Double], size: CGSize) -> [CGPoint] {
        let offset = Self.slots - values.count
        return values.enumerated().map { index, value in
            CGPoint(x: x(forSlot: offset + index, width: size.width), y: y(for: value, height: size.height))
        }
    }

    private func polyline(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }

    private func x(forSlot slot: Int, width: CGFloat) -> CGFloat {
        CGFloat(slot) / CGFloat(Self.slots - 1) * width
    }

    private func y(for value: Double, height: CGFloat) -> CGFloat {
        guard maxValue > 0 else { return height }
        return height * (1 - CGFloat(min(max(value / maxValue, 0), 1)))
    }

    private func axisLabels(height: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            Text(label(for: maxValue)).padding(.top, 2)
            Text(label(for: maxValue / 2)).padding(.top, height / 2 + 2)
        }
        .font(.system(size: 10).monospacedDigit())
        .foregroundStyle(Theme.Palette.textTertiary)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .allowsHitTesting(false)
    }

    private func label(for value: Double) -> String {
        kind == .cpu ? MonitorFormat.percent(value) : MonitorFormat.rate(value)
    }

    // MARK: Hover

    /// Slot under the pointer, only where there is a sample.
    private func slot(at x: CGFloat, width: CGFloat) -> Int? {
        guard width > 0, !primaryValues.isEmpty else { return nil }
        let slot = min(max(Int((x / width * CGFloat(Self.slots - 1)).rounded()), 0), Self.slots - 1)
        return slot >= Self.slots - primaryValues.count ? slot : nil
    }

    private func value(_ values: [Double], slot: Int) -> Double? {
        let index = slot - (Self.slots - values.count)
        return values.indices.contains(index) ? values[index] : nil
    }

    @ViewBuilder
    private func hoverOverlay(slot: Int, size: CGSize) -> some View {
        let px = x(forSlot: slot, width: size.width)
        let first = value(primaryValues, slot: slot)
        let second = value(secondaryValues, slot: slot)
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.Palette.hairlineStrong).frame(width: 0.5, height: size.height).offset(x: px)
            if let second { dot(Theme.Palette.textTertiary).offset(x: px - 3.5, y: y(for: second, height: size.height) - 3.5) }
            if let first { dot(Theme.Palette.brand).offset(x: px - 3.5, y: y(for: first, height: size.height) - 3.5) }
            tooltip(slot: slot, first: first ?? 0, second: second ?? 0)
                .fixedSize()
                .frame(width: 140)
                .offset(x: min(max(px, 70), max(70, size.width - 70)) - 70, y: 4)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func dot(_ tint: Color) -> some View {
        Circle().fill(Theme.Palette.canvas).overlay(Circle().strokeBorder(tint, lineWidth: 1.5)).frame(width: 7, height: 7)
    }

    private func tooltip(slot: Int, first: Double, second: Double) -> some View {
        let secondsAgo = (Self.slots - 1 - slot) * Self.sampleSeconds
        let (lead, trail): (String, String) = kind == .cpu
            ? (String(localized: "CPU \(SystemFormat.percent(first))"),
               String(localized: "Memory \(MonitorFormat.percent(second))"))
            : ("↓ \(MonitorFormat.rate(first))", "↑ \(MonitorFormat.rate(second))")
        return VStack(alignment: .leading, spacing: 1) {
            Text(secondsAgo == 0 ? String(localized: "Now") : String(localized: "\(secondsAgo) s ago"))
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.Palette.textTertiary)
            HStack(spacing: 8) {
                Text(lead).fontWeight(.semibold).foregroundStyle(Theme.Palette.textPrimary)
                Text(trail).foregroundStyle(Theme.Palette.textSecondary)
            }
            .font(.system(size: 11.5).monospacedDigit())
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.glass))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5))
        .shadow(color: Theme.Palette.floatingShadow, radius: 12, y: 6) // perf-guard: allow (hover tooltip only, not drawn while idle)
    }
}

/// Demo number formats for the System page.
enum SystemFormat {
    /// Demo `pctTxt`: one decimal under 10%, whole numbers above ("4.2%", "18%").
    static func percent(_ fraction: Double) -> String {
        let value = max(0, fraction) * 100
        return value < 10 ? String(format: "%.1f%%", value) : "\(Int(value.rounded()))%"
    }

    /// Demo `cpu1`: always one decimal ("22.6%").
    static func cpu(_ percent: Double) -> String {
        String(format: "%.1f%%", max(0, percent))
    }

    /// A "nice" chart ceiling at or above `peak`: 1, 2, 4 or 5 × 10ⁿ.
    static func niceCeiling(_ peak: Double, minimum: Double) -> Double {
        let target = max(peak * 1.1, minimum)
        let magnitude = pow(10, floor(log10(target)))
        let step = [1.0, 2, 4, 5, 10].first { $0 * magnitude >= target } ?? 10
        return step * magnitude
    }

    /// Splits "158 GB" into ("158", "GB") for the big-number + small-unit meters.
    static func split(_ text: String) -> (number: String, unit: String) {
        guard let space = text.lastIndex(of: " ") else { return (text, "") }
        return (String(text[..<space]), String(text[text.index(after: space)...]))
    }
}
