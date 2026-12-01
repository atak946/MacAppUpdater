import MonitorCore
import SwiftUI

/// "Usage history" section: which apps kept the Mac busy over the last hour, 6 hours or day — a CPU
/// timeline with sustained stretches in amber, those stretches as callouts, the top apps, and the
/// recording switches. Redraws only when a minute is recorded or the window changes.
struct UsageHistorySection: View {
    /// Nil when recording was off at launch.
    let model: UsageHistoryModel?
    /// Opens the Processes page on an app id.
    let onShow: (String) -> Void

    @AppStorage("system.usageWindow") private var window: UsageWindow = .day

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SystemSectionHead(title: String(localized: "Usage history"), note: String(localized: "Which apps kept your Mac busy")) {
                EmptyView()
            }
            VStack(spacing: 0) {
                header
                if let model, model.isRecordingEnabled, !model.history.isEmpty {
                    UsageHistoryContent(model: model, window: window, onShow: onShow)
                } else {
                    Text(emptyMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                }
                footer
            }
            .demoCard()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(window.heading).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Text(window.detail).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
            Spacer(minLength: 0)
            DemoSegmented(items: UsageWindow.allCases.map { DemoSegmented<UsageWindow>.Item(option: $0, title: $0.title) }, selection: $window)
        }
        .lineLimit(1)
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 10, trailing: 16))
    }

    private var emptyMessage: String {
        guard let model else {
            return UsageHistoryModel.isEnabled(in: .standard)
                ? String(localized: "Recording starts the next time App Updater opens.")
                : String(localized: "Usage history recording is off.")
        }
        return model.isRecordingEnabled
            ? String(localized: "Recording… the first entries appear after a couple of minutes.")
            : String(localized: "Usage history recording is off.")
    }

    /// `.uh-foot`: what is recorded, and the notify / record switches.
    private var footer: some View {
        HStack(spacing: 10) {
            Text("Recorded once a minute in the background · kept for 24 hours")
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if let model {
                switchLabel(String(localized: "Notify me about sustained high CPU"), isOn: model.notifiesSustainedUsage) {
                    model.notifiesSustainedUsage = $0
                }
                .disabled(!model.isRecordingEnabled)
            }
            switchLabel(String(localized: "Record"), isOn: model?.isRecordingEnabled ?? UsageHistoryModel.isEnabled(in: .standard)) { isOn in
                if let model {
                    model.setRecording(isOn)
                } else {
                    UserDefaults.standard.set(isOn, forKey: UsageHistoryModel.enabledDefaultsKey)
                }
            }
        }
        .font(.system(size: 12))
        .padding(EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 16))
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private func switchLabel(_ title: String, isOn: Bool, onChange: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(Theme.Palette.textPrimary)
            GlassToggle(isOn: isOn, onChange: onChange).accessibilityLabel(Text(title))
        }
        .fixedSize()
    }
}

/// Timeline, sustained stretches and the top apps for one window.
private struct UsageHistoryContent: View {
    let model: UsageHistoryModel
    let window: UsageWindow
    let onShow: (String) -> Void

    var body: some View {
        let hogs = model.sustainedHogs(window)
        let apps = model.topApps(window)
        VStack(spacing: 0) {
            timeline
            if !hogs.isEmpty {
                VStack(spacing: 6) {
                    ForEach(hogs.sorted { $0.runEndedAt > $1.runEndedAt }.prefix(2)) { hog in hogRow(hog) }
                }
                .padding(EdgeInsets(top: 12, leading: 16, bottom: 4, trailing: 16))
            }
            table(apps, hogIDs: Set(hogs.map(\.id)))
        }
    }

    // MARK: Timeline

    private var timeline: some View {
        let buckets = model.timeline(window)
        let ceiling = max(100, (buckets.map(\.cpuPercent).max() ?? 0) * 1.1)
        return VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(buckets) { bucket in
                    UnevenRoundedRectangle(topLeadingRadius: 1.5, topTrailingRadius: 1.5, style: .continuous)
                        .fill(bucket.isHog ? Theme.Palette.warning.opacity(0.9) : Theme.Palette.textTertiary.opacity(0.55))
                        .frame(height: max(1, 48 * CGFloat(min(bucket.cpuPercent / ceiling, 1))))
                        .help(String(localized: "\(bucket.start.formatted(date: .omitted, time: .shortened)) · \(SystemFormat.cpu(bucket.cpuPercent)) CPU"))
                }
            }
            .frame(height: 48, alignment: .bottom)
            .accessibilityLabel(Text("Total CPU over time"))
            HStack {
                ForEach(Array(axisLabels.enumerated()), id: \.offset) { index, label in
                    if index > 0 { Spacer(minLength: 4) }
                    Text(label)
                }
            }
            .font(.system(size: 10.5))
            .foregroundStyle(Theme.Palette.textTertiary)
            .padding(.top, 4)
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
            .padding(.top, 5)
        }
        .padding(EdgeInsets(top: 4, leading: 16, bottom: 0, trailing: 16))
    }

    /// "60 min ago … now", "06:00 08:00 10:00 now", "Yesterday 12:00 18:00 00:00 06:00 now".
    private var axisLabels: [String] {
        let now = Date()
        let time = { (hoursAgo: Double) in now.addingTimeInterval(-hoursAgo * 3600).formatted(date: .omitted, time: .shortened) }
        switch window {
        case .hour:
            return [String(localized: "60 min ago"), "45", "30", "15", String(localized: "now")]
        case .sixHours:
            return [time(6), time(4), time(2), String(localized: "now")]
        case .day:
            return [String(localized: "Yesterday \(time(24))"), time(18), time(12), time(6), String(localized: "now")]
        }
    }

    // MARK: Hogs

    /// `.hog`: an amber row per sustained stretch.
    private func hogRow(_ hog: SustainedHog) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 9) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.Palette.warning)
                .frame(width: 14)
            appIcon(hog.bundlePath, size: 20)
            (Text(hog.name).fontWeight(.medium)
                + Text(" averaged \(SystemFormat.wholePercent(hog.runAverageCPUPercent)) CPU for \(SystemFormat.shortDuration(hog.runDuration))"))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            // A static string: `Text(_:style: .relative)` would redraw every second.
            Text(Self.when(hog.runEndedAt)).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
            HoverIconButton(symbol: "chevron.right", help: String(localized: "Show in Processes")) { onShow(hog.id) }
        }
        .padding(.leading, 11)
        .padding(.trailing, 6)
        .frame(height: 36)
        .background(shape.fill(Theme.Palette.warning.opacity(0.055)))
        .overlay(shape.strokeBorder(Theme.Palette.warning.opacity(0.23), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
    }

    /// "25 minutes ago" within two hours, else "Today, 08:40" / the date and time.
    private static func when(_ date: Date) -> String {
        if Date().timeIntervalSince(date) < 2 * 3600 { return date.formatted(.relative(presentation: .named)) }
        let time = date.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(date)
            ? String(localized: "Today, \(time)")
            : date.formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: Table

    private func table(_ apps: [AppUsageSummary], hogIDs: Set<String>) -> some View {
        let peak = max(apps.first?.averageCPUPercent ?? 0, 0.1)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Color.clear.frame(width: 24, height: 1)
                Text("Application").frame(maxWidth: .infinity, alignment: .leading)
                Text("Average CPU").frame(width: 150, alignment: .trailing)
                Text("Peak memory").frame(width: 96, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.Palette.textTertiary)
            .padding(.horizontal, 16)
            .frame(height: 28)
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                HStack(spacing: 10) {
                    appIcon(app.bundlePath, size: 24)
                    HStack(spacing: 6) {
                        Text(app.name).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary)
                        if hogIDs.contains(app.id) {
                            Text("Sustained high CPU").font(.system(size: 11.5)).foregroundStyle(Theme.Palette.warning)
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SystemMeterCell(fraction: app.averageCPUPercent / peak, value: SystemFormat.cpu(app.averageCPUPercent))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .frame(width: 150)
                    Text(MonitorFormat.bytes(app.peakMemoryBytes))
                        .monospacedDigit()
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .frame(width: 96, alignment: .trailing)
                }
                .font(.system(size: 12.5))
                .padding(.horizontal, 16)
                .frame(height: 40)
                .overlay(alignment: .top) { if index > 0 { DemoRowSeparator(leading: 50) } }
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func appIcon(_ bundlePath: String?, size: CGFloat) -> some View {
        if let image = model.icon(forBundlePath: bundlePath) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            DemoGlyph(symbol: "app", size: size)
        }
    }
}

extension UsageWindow {
    var title: String {
        switch self {
        case .hour: String(localized: "1h")
        case .sixHours: String(localized: "6h")
        case .day: String(localized: "24h")
        }
    }

    var heading: String {
        switch self {
        case .hour: String(localized: "Last hour")
        case .sixHours: String(localized: "Last 6 hours")
        case .day: String(localized: "Last 24 hours")
        }
    }

    /// What one bar of the timeline covers.
    var detail: String {
        switch self {
        case .hour: String(localized: "60 one-minute samples")
        case .sixHours: String(localized: "Every bar is 10 minutes")
        case .day: String(localized: "Every bar is 30 minutes")
        }
    }
}
