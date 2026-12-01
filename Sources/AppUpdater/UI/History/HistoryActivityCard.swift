import SwiftUI

/// `.act-card`: counts for the period beside a per-day bar chart.
struct HistoryActivityCard: View {
    let content: HistoryPageContent

    var body: some View {
        HStack(spacing: 0) {
            stats
                .frame(width: 208)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .trailing) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
            HistoryActivityChart(content: content)
        }
        .fixedSize(horizontal: false, vertical: true)
        .demoCard()
        .padding(.horizontal, 28)
        .padding(.bottom, 22)
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 9) {
            stat(content.updatedCount, String(localized: "updated"), Theme.Palette.success, isQuiet: true)
            stat(content.failedCount, String(localized: "failed"), Theme.Palette.danger)
            stat(content.rolledBackCount, String(localized: "rolled back"), Theme.Palette.warning)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stat(_ value: Int, _ label: String, _ tint: Color, isQuiet: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(tint).frame(width: 7, height: 7).offset(y: -1).frame(width: 8)
            Text(verbatim: "\(value)")
                .font(.system(size: 19, weight: .semibold).monospacedDigit())
                .tracking(-0.28)
                .foregroundStyle(isQuiet ? Theme.Palette.textSecondary : Theme.Palette.textPrimary)
                .frame(width: 34, alignment: .trailing)
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// `.act-chart`: one stacked bar per day — updated, rolled back, failed — today darker.
private struct HistoryActivityChart: View {
    let content: HistoryPageContent

    private static let chartHeight: CGFloat = 58
    private static let unit: CGFloat = 13

    var body: some View {
        let days = content.activity
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Updates per day").fontWeight(.semibold).foregroundStyle(Theme.Palette.textSecondary)
                Spacer(minLength: 8)
                Text(paceText).foregroundStyle(Theme.Palette.textTertiary)
            }
            .font(.system(size: 11.5))
            .padding(.bottom, 8)
            bars(days)
            axis(days).padding(.top, 5)
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 10, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "3.1 GB downloaded · about 1 a day".
    private var paceText: String {
        let downloaded = content.downloadedBytes
        guard downloaded > 0 else { return pace }
        return String(localized: "\(HistoryFormat.bytes(downloaded)) downloaded") + " · " + pace
    }

    private var pace: String {
        let pace = content.perDay
        if pace == 0 { return String(localized: "nothing in this period") }
        if pace < 0.75 { return String(localized: "less than 1 a day") }
        return String(localized: "about \(Int(pace.rounded())) a day")
    }

    private func bars(_ days: [HistoryDayActivity]) -> some View {
        let peak = CGFloat(max(4, days.map(\.total).max() ?? 0))
        let unit = min(Self.unit, Self.chartHeight / peak)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                bar(day, unit: unit, isToday: index == days.count - 1)
            }
        }
        .frame(height: Self.chartHeight, alignment: .bottom)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairlineStrong).frame(height: 0.5) }
    }

    private func bar(_ day: HistoryDayActivity, unit: CGFloat, isToday: Bool) -> some View {
        VStack(spacing: 1) {
            Spacer(minLength: 0)
            segment(day.failed, unit: unit, tint: Theme.Palette.danger)
            segment(day.rolledBack, unit: unit, tint: Theme.Palette.warning)
            segment(day.updated, unit: unit, tint: isToday ? Theme.Palette.textSecondary : Theme.Palette.ramp[4])
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .help(tooltip(day))
        .accessibilityElement()
        .accessibilityLabel(tooltip(day))
    }

    @ViewBuilder
    private func segment(_ count: Int, unit: CGFloat, tint: Color) -> some View {
        if count > 0 {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(tint)
                .frame(height: max(1, CGFloat(count) * unit - 1))
        }
    }

    private func tooltip(_ day: HistoryDayActivity) -> String {
        var parts = [String(localized: "\(day.updated) updated")]
        if day.failed > 0 { parts.append(String(localized: "\(day.failed) failed")) }
        if day.rolledBack > 0 { parts.append(String(localized: "\(day.rolledBack) rolled back")) }
        return "\(HistoryDates.short(day.day)): \(parts.joined(separator: ", "))"
    }

    /// Five labels spread over the days, the last one "Today".
    private func axis(_ days: [HistoryDayActivity]) -> some View {
        let step = max(1, (days.count - 1) / 4)
        let marks = stride(from: 0, to: days.count - 1, by: step).prefix(4).map { HistoryDates.short(days[$0].day) }
        return HStack {
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                Text(verbatim: mark)
                Spacer(minLength: 0)
            }
            Text("Today")
        }
        .font(.system(size: 11))
        .foregroundStyle(Theme.Palette.textTertiary)
    }
}

/// History filter row: outcome segments, the period menu and how many events show.
struct HistoryFilterBar: View {
    let content: HistoryPageContent
    @Binding var outcome: HistoryOutcomeFilter
    @Binding var period: HistoryPeriod

    var body: some View {
        HStack(spacing: 10) {
            segments
            HistoryPeriodMenu(period: $period, counts: periodCount)
            Spacer(minLength: 0)
            Text(content.visible.count == 1 ? String(localized: "Showing 1 event") : String(localized: "Showing \(content.visible.count) events"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
    }

    private func periodCount(_ option: HistoryPeriod) -> Int {
        HistoryPageContent(entries: content.entries, outcome: .all, period: option, search: "").inPeriod.count
    }

    private var segments: some View {
        HStack(spacing: 0) {
            ForEach(HistoryOutcomeFilter.allCases, id: \.self) { option in
                let isOn = option == outcome
                Button { outcome = option } label: {
                    HStack(spacing: 5) {
                        Text(option.title).foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                        Text(verbatim: "\(content.count(option))")
                            .fontWeight(.medium)
                            .foregroundStyle(isOn ? Theme.Palette.textSecondary : Theme.Palette.textTertiary)
                    }
                    .font(.system(size: 12).monospacedDigit())
                    .padding(.horizontal, 11)
                    .frame(height: 24)
                    .background {
                        if isOn {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Theme.Palette.control)
                                .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.track))
    }
}

/// `.menu-btn` + `.menu`: the period picker with a count per choice.
struct HistoryPeriodMenu: View {
    @Binding var period: HistoryPeriod
    let counts: (HistoryPeriod) -> Int

    private static let order: [HistoryPeriod] = [.lastWeek, .lastMonth, .lastYear]

    var body: some View {
        Menu {
            ForEach(Self.order, id: \.self) { option in item(option) }
            Divider()
            item(.allTime)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar").font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
                Text(period.title).font(.system(size: 12.5)).foregroundStyle(Theme.Palette.textPrimary)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.Palette.textTertiary)
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.Palette.control))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(Theme.Palette.controlLine, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.08), radius: 0.5, y: 0.5)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Period")
    }

    private func item(_ option: HistoryPeriod) -> some View {
        Toggle(isOn: Binding(get: { period == option }, set: { if $0 { period = option } })) {
            Text(verbatim: "\(option.title)    \(counts(option))")
        }
    }
}
