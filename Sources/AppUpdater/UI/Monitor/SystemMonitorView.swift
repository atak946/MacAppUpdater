import MonitorCore
import SwiftUI

/// System (docs/ideas/ui-redesign/pages/system.html): a calm live monitor. One focal point (a
/// sustained-CPU callout when there is one), then meters, two live charts, top consumers, cores,
/// battery and the 24-hour usage record.
struct SystemMonitorView: View {
    let model: MonitorModel
    /// Opens the Processes page; nil hides the toolbar button and the "Show in Processes" links.
    var onShowProcesses: (() -> Void)?

    @State private var controller = SystemLiveController()
    @AppStorage("system.dismissedHog") private var dismissedHog = ""

    private var hardware: SystemHardwareInfo { SystemHardwareInfo.current }

    var body: some View {
        let live = controller.frozen ?? SystemLiveFrame(model: model)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DemoPageHead(title: String(localized: "System"), summary: summary(live.snapshot))
                    .padding(.bottom, 2)
                if let hog = recentHog {
                    SystemHogCallout(
                        hog: hog, icon: model.usageHistory?.icon(forBundlePath: hog.bundlePath),
                        wasNotified: model.usageHistory?.wasNotified(about: hog) ?? false,
                        onShow: { showProcesses(selecting: hog.id) },
                        onDismiss: { withAnimation(Theme.Motion.hover) { dismissedHog = Self.key(for: hog) } }
                    )
                    .padding(.horizontal, 28)
                    .padding(.bottom, 22)
                    .transition(.opacity.combined(with: .offset(y: -4)))
                }
                SystemMetersCard(live: live).padding(.horizontal, 28).padding(.bottom, 24)
                SystemChartsRow(live: live).padding(.horizontal, 28).padding(.bottom, 24)
                consumersAndSide(live).padding(.horizontal, 28).padding(.bottom, 24)
                UsageHistorySection(model: model.usageHistory, onShow: { showProcesses(selecting: $0) })
                    .padding(.horizontal, 28)
            }
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.Palette.canvas)
        .monitorObservation(model, demand: .processes)
        .windowToolbar {
            SystemToolbarItems(controller: controller, model: model, onShowProcesses: onShowProcesses)
        }
    }

    // MARK: Header

    /// "MacBook Pro · Apple M2 Pro · 16 GB memory · 10 cores · up 6 days, 4 hours · thermal state normal".
    private func summary(_ snapshot: SystemSnapshot?) -> Text {
        guard let snapshot else { return Text("Reading sensors…") }
        let strong = { (text: String) in Text(verbatim: text).foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium) }
        var text = Text(verbatim: "")
        for name in [hardware.modelName, hardware.chipName].compactMap({ $0 }) {
            text = text + Text(verbatim: "\(name) · ")
        }
        text = text + strong(MonitorFormat.bytes(snapshot.memory.totalBytes)) + Text(" memory · ")
            + strong("\(snapshot.perCoreUsage.count)") + Text(" cores · up ")
            + strong(SystemFormat.longDuration(snapshot.uptime)) + Text(verbatim: " · ")
        let thermal = Text(thermalPhrase(snapshot.thermal))
        switch snapshot.thermal {
        case .nominal, .fair: return text + thermal
        case .serious: return text + thermal.foregroundStyle(Theme.Palette.warning).fontWeight(.medium)
        case .critical: return text + thermal.foregroundStyle(Theme.Palette.danger).fontWeight(.medium)
        }
    }

    private func thermalPhrase(_ level: ThermalLevel) -> String {
        switch level {
        case .nominal: String(localized: "thermal state normal")
        case .fair: String(localized: "thermal state fair")
        case .serious: String(localized: "thermal state serious")
        case .critical: String(localized: "thermal state critical")
        }
    }

    // MARK: Callout

    /// The latest sustained stretch of the last six hours, unless the user dismissed it.
    private var recentHog: SustainedHog? {
        guard let history = model.usageHistory else { return nil }
        let cutoff = Date().addingTimeInterval(-6 * 3600)
        let latest = history.sustainedHogs(.sixHours).filter { $0.runEndedAt > cutoff }.max { $0.runEndedAt < $1.runEndedAt }
        guard let latest, Self.key(for: latest) != dismissedHog else { return nil }
        return latest
    }

    private static func key(for hog: SustainedHog) -> String {
        "\(hog.id)@\(Int(hog.endedAt.timeIntervalSince1970))"
    }

    private func showProcesses(selecting groupID: String?) {
        model.select(groupID)
        onShowProcesses?()
    }

    // MARK: Consumers + side column

    private func consumersAndSide(_ live: SystemLiveFrame) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                SystemSectionHead(title: String(localized: "Top consumers"), note: String(localized: "Right now")) {
                    if onShowProcesses != nil {
                        DemoLinkButton(title: String(localized: "All processes ›")) { showProcesses(selecting: nil) }
                    }
                }
                SystemTopConsumers(model: model, live: live) { showProcesses(selecting: $0.id) }
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    SystemSectionHead(title: String(localized: "Per core")) {
                        if let chip = hardware.chipName { Text(verbatim: chip) }
                    }
                    SystemCoresCard(
                        usage: live.snapshot?.perCoreUsage ?? [],
                        performanceCores: hardware.performanceCores, efficiencyCores: hardware.efficiencyCores,
                        isLoading: live.snapshot == nil
                    )
                }
                if let battery = live.snapshot?.battery {
                    VStack(alignment: .leading, spacing: 0) {
                        SystemSectionHead(title: String(localized: "Battery")) {
                            if let health = battery.health {
                                Text(health >= 0.8 ? String(localized: "Normal health") : String(localized: "Reduced capacity"))
                            }
                        }
                        SystemBatteryCard(battery: battery)
                    }
                }
            }
            .frame(width: 300)
        }
    }
}

/// `.meters`: CPU, memory and disk as three columns of one card, split by hairlines.
private struct SystemMetersCard: View {
    let live: SystemLiveFrame

    private var snapshot: SystemSnapshot? { live.snapshot }
    private var isLoading: Bool { snapshot == nil }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            cpu
            Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5)
            memory
            Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5)
            disk
        }
        .fixedSize(horizontal: false, vertical: true)
        .demoCard()
    }

    private var cpu: some View {
        let usage = snapshot?.cpuUsage ?? 0
        return SystemMeterColumn(
            title: String(localized: "CPU"), symbol: "cpu",
            value: "\(Int((usage * 100).rounded()))", unit: "%",
            segments: [.init(id: 0, fraction: usage, tint: Self.cpuTint(usage))],
            rows: [
                .init(label: String(localized: "User"), value: SystemFormat.percent(snapshot?.cpuUserUsage ?? 0)),
                .init(label: String(localized: "System"), value: SystemFormat.percent(snapshot?.cpuSystemUsage ?? 0)),
                .init(label: String(localized: "Peak, last 2 min"), value: SystemFormat.percent(live.cpu.max() ?? 0)),
                .init(label: String(localized: "Processes"), value: live.hasProcessSample ? "\(live.processCount)" : "—"),
            ],
            isLoading: isLoading
        )
    }

    private var memory: some View {
        let stats = snapshot?.memory
        let total = Double(max(stats?.totalBytes ?? 1, 1))
        let appWired = (stats?.appBytes ?? 0) + (stats?.wiredBytes ?? 0)
        let used = Double(stats?.usedBytes ?? 0) / 1_073_741_824
        let compressedTint = Theme.Palette.brand.opacity(0.45)
        return SystemMeterColumn(
            title: String(localized: "Memory"), symbol: "memorychip",
            value: used.formatted(.number.precision(.fractionLength(1))),
            unit: String(localized: "of \(MonitorFormat.bytes(stats?.totalBytes ?? 0))"),
            segments: [
                .init(id: 0, fraction: Double(appWired) / total, tint: Theme.Palette.brand),
                .init(id: 1, fraction: Double(stats?.compressedBytes ?? 0) / total, tint: compressedTint),
            ],
            rows: [
                .init(label: String(localized: "App & wired"), value: MonitorFormat.bytes(appWired), swatch: Theme.Palette.brand),
                .init(label: String(localized: "Compressed"), value: MonitorFormat.bytes(stats?.compressedBytes ?? 0),
                      swatch: compressedTint),
                .init(label: String(localized: "Swap used"), value: MonitorFormat.bytes(stats?.swapUsedBytes ?? 0)),
                .init(label: String(localized: "Pressure"), value: pressureTitle(stats?.pressure),
                      statusTint: pressureTint(stats?.pressure)),
            ],
            isLoading: isLoading
        )
    }

    private var disk: some View {
        let stats = snapshot?.disk
        let total = stats?.totalBytes ?? 0
        let free = stats?.availableBytes ?? 0
        let usedFraction = total > 0 ? Double(total - free) / Double(total) : 0
        let (number, unit) = SystemFormat.split(MonitorFormat.diskBytes(free))
        let tint = usedFraction >= 0.9 ? Theme.Palette.danger : usedFraction >= 0.8 ? Theme.Palette.warning : Theme.Palette.brand
        return SystemMeterColumn(
            title: String(localized: "Disk"), symbol: "internaldrive",
            value: number, unit: String(localized: "\(unit) free"),
            segments: [.init(id: 0, fraction: usedFraction, tint: tint)],
            rows: [
                .init(label: String(localized: "Used"), value: MonitorFormat.diskBytes(total - free)),
                .init(label: String(localized: "Capacity"), value: MonitorFormat.diskBytes(total)),
                .init(label: String(localized: "Read"), value: snapshot?.diskIO.map { MonitorFormat.rate($0.readBytesPerSecond) } ?? "—"),
                .init(label: String(localized: "Write"), value: snapshot?.diskIO.map { MonitorFormat.rate($0.writeBytesPerSecond) } ?? "—"),
            ],
            isLoading: isLoading
        )
    }

    private static func cpuTint(_ fraction: Double) -> Color {
        fraction >= 0.85 ? Theme.Palette.danger : fraction >= 0.6 ? Theme.Palette.warning : Theme.Palette.brand
    }

    private func pressureTitle(_ pressure: MemoryPressure?) -> String {
        switch pressure {
        case .warning: String(localized: "Elevated")
        case .critical: String(localized: "High")
        default: String(localized: "Normal")
        }
    }

    private func pressureTint(_ pressure: MemoryPressure?) -> Color {
        switch pressure {
        case .warning: Theme.Palette.warning
        case .critical: Theme.Palette.danger
        default: Theme.Palette.success
        }
    }
}

/// `.charts`: CPU load (with memory) and network throughput over the last two minutes.
private struct SystemChartsRow: View {
    let live: SystemLiveFrame

    private var isLoading: Bool { live.snapshot == nil }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            SystemChartCard(
                title: String(localized: "CPU load"),
                value: isLoading ? "—" : SystemFormat.percent(live.cpu.last ?? 0),
                legend: [
                    SystemChartLegendEntry(title: String(localized: "CPU"), value: isLoading ? "—" : SystemFormat.percent(live.cpu.last ?? 0),
                          tint: Theme.Palette.brand),
                    SystemChartLegendEntry(title: String(localized: "Memory"), value: isLoading ? "—" : MonitorFormat.percent(live.memory.last ?? 0),
                          tint: Theme.Palette.textTertiary),
                ],
                axis: axis
            ) {
                plot(SystemLiveChart(kind: .cpu, primary: live.cpu, secondary: live.memory, maxValue: 1))
            }
            SystemChartCard(
                title: String(localized: "Network"),
                value: isLoading ? "—" : MonitorFormat.rate((live.networkIn.last ?? 0) + (live.networkOut.last ?? 0)),
                legend: [
                    SystemChartLegendEntry(title: String(localized: "In"), value: isLoading ? "—" : MonitorFormat.rate(live.networkIn.last ?? 0),
                          tint: Theme.Palette.brand),
                    SystemChartLegendEntry(title: String(localized: "Out"), value: isLoading ? "—" : MonitorFormat.rate(live.networkOut.last ?? 0),
                          tint: Theme.Palette.textTertiary),
                ],
                axis: networkAxis
            ) {
                plot(SystemLiveChart(kind: .network, primary: live.networkIn, secondary: live.networkOut, maxValue: networkCeiling))
            }
        }
    }

    private var axis: [String] {
        [String(localized: "2 minutes ago"), String(localized: "1 min"), String(localized: "now")]
    }

    /// The middle label names the connection ("Wi‑Fi", "Ethernet", "Wi‑Fi · Home") when one is known.
    private var networkAxis: [String] {
        guard let interface = live.snapshot?.networkInterface else { return axis }
        return [axis[0], SystemFormat.interfaceLabel(interface), axis[2]]
    }

    /// At least 1 MB/s so a quiet connection doesn't fill the plot with noise.
    private var networkCeiling: Double {
        SystemFormat.niceCeiling((live.networkIn + live.networkOut).max() ?? 0, minimum: 1_000_000)
    }

    @ViewBuilder
    private func plot(_ chart: SystemLiveChart) -> some View {
        if isLoading || live.cpu.isEmpty {
            Text("Waiting for the first sample…")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            chart
        }
    }
}
