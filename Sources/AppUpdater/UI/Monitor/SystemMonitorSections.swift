import MonitorCore
import Observation
import SwiftUI

// Pieces of the System page (docs/ideas/ui-redesign/pages/system.html) around the meters and charts.

/// The numbers one render of the System page shows. Live, it is read from the model on every pass;
/// paused, the page keeps showing the frame captured when the user paused.
@MainActor
struct SystemLiveFrame {
    let snapshot: SystemSnapshot?
    let cpu: [Double]
    let memory: [Double]
    let networkIn: [Double]
    let networkOut: [Double]
    let top: [ProcessGroup]
    let processCount: Int
    let hasProcessSample: Bool

    init(model: MonitorModel) {
        snapshot = model.snapshot
        cpu = Array(model.cpuHistory.values.suffix(SystemLiveChart.slots))
        memory = Array(model.memoryHistory.values.suffix(SystemLiveChart.slots))
        networkIn = Array(model.networkInHistory.values.suffix(SystemLiveChart.slots))
        networkOut = Array(model.networkOutHistory.values.suffix(SystemLiveChart.slots))
        top = model.topGroups(5)
        processCount = model.processList.count
        hasProcessSample = model.hasProcessSample
    }
}

/// Pause state shared by the page and its toolbar items (which are captured once, so they need an
/// observable source rather than the page's `@State`).
@MainActor
@Observable
final class SystemLiveController {
    private(set) var frozen: SystemLiveFrame?
    var isPaused: Bool { frozen != nil }

    func toggle(model: MonitorModel) {
        frozen = frozen == nil ? SystemLiveFrame(model: model) : nil
    }
}

/// Toolbar: live pill, pause (⌘P) and the way to the Processes page.
struct SystemToolbarItems: View {
    let controller: SystemLiveController
    let model: MonitorModel
    let onShowProcesses: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(controller.isPaused ? Theme.Palette.textTertiary : Theme.Palette.success).frame(width: 6, height: 6)
            Text(controller.isPaused ? String(localized: "Paused") : String(localized: "Updating every 2 s"))
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.Palette.textSecondary)
        .fixedSize()
        Button { controller.toggle(model: model) } label: {
            Image(systemName: controller.isPaused ? "play.fill" : "pause.fill")
                .foregroundStyle(controller.isPaused ? Theme.Palette.brand : Theme.Palette.textSecondary)
        }
        .buttonStyle(IconButtonStyle())
        .keyboardShortcut("p", modifiers: .command)
        .help(controller.isPaused ? String(localized: "Resume live updates (⌘P)") : String(localized: "Pause live updates (⌘P)"))
        if let onShowProcesses {
            Button(action: onShowProcesses) { Label("Processes", systemImage: "list.bullet").labelStyle(.titleAndIcon) }
                .buttonStyle(.secondary)
                .help("All processes")
        }
    }
}

/// `.ov-sec-h`: 13 pt title, quiet note, then meta text or a link on the right.
struct SystemSectionHead<Trailing: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            if let note {
                Text(note).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Palette.textTertiary)
            }
            Spacer(minLength: 0)
            trailing.font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
        }
        .lineLimit(1)
        .padding(.horizontal, 2)
        .padding(.bottom, 8)
    }
}

/// `.hog-callout`: the most recent app that kept the CPU busy, the page's one focal point.
struct SystemHogCallout: View {
    let hog: SustainedHog
    let icon: NSImage?
    /// The app posted a notification about this run.
    var wasNotified = false
    let onShow: () -> Void
    let onDismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(spacing: 14) {
            if let icon {
                Image(nsImage: icon).resizable().interpolation(.high).frame(width: 40, height: 40)
            } else {
                DemoGlyph(symbol: "cpu", size: 40)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 11, weight: .semibold))
                    Text("Sustained high CPU")
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.Palette.warning)
                .padding(.bottom, 2)
                Text("\(hog.name) averaged \(SystemFormat.wholePercent(hog.runAverageCPUPercent)) CPU for \(SystemFormat.longDuration(hog.runDuration))")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(meta)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .padding(.top, 3)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Button("Show in Processes", action: onShow).buttonStyle(.secondary).controlSize(.small)
                HoverIconButton(symbol: "xmark", help: String(localized: "Dismiss"), action: onDismiss)
            }
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(shape.fill(Theme.Palette.warning.opacity(colorScheme == .dark ? 0.065 : 0.05)))
        .overlay(shape.strokeBorder(Theme.Palette.warning.opacity(colorScheme == .dark ? 0.24 : 0.22), lineWidth: 0.5))
    }

    /// "10:58 – 11:36 · ended 25 minutes ago · mostly “Google Chrome Helper (Renderer)” · you were notified".
    private var meta: String {
        let start = hog.runStartedAt.formatted(date: .omitted, time: .shortened)
        let end = hog.runEndedAt.formatted(date: .omitted, time: .shortened)
        let ended = hog.runEndedAt.formatted(.relative(presentation: .named))
        let range = "\(start) – \(end)"
        var parts = [String(localized: "\(range) · ended \(ended)")]
        if let process = hog.topProcessName, process != hog.name {
            parts.append(String(localized: "mostly “\(process)”"))
        }
        if wasNotified { parts.append(String(localized: "you were notified")) }
        return parts.joined(separator: " · ")
    }
}

/// `.tc`: the five groups using the most CPU right now, with Quit and Show in Processes on hover.
struct SystemTopConsumers: View {
    let model: MonitorModel
    let live: SystemLiveFrame
    let onShowProcesses: (ProcessGroup) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if live.top.isEmpty {
                VStack(spacing: 4) {
                    if !live.hasProcessSample {
                        RoundedRectangle(cornerRadius: 4).fill(Theme.Palette.sunken).frame(width: 160, height: 10)
                    }
                    Text(live.hasProcessSample ? String(localized: "No processes reported.") : String(localized: "Reading processes…"))
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                header
                let peak = max(live.top.first?.cpuPercent ?? 0, 0.1)
                ForEach(Array(live.top.enumerated()), id: \.element.id) { index, group in
                    SystemConsumerRow(
                        model: model, group: group, fraction: group.cpuPercent / peak, showsSeparator: index > 0,
                        onShow: { onShowProcesses(group) }
                    )
                }
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
        .demoCard()
    }

    private var header: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 24, height: 1)
            Text("Application").frame(maxWidth: .infinity, alignment: .leading)
            Text("CPU").frame(width: 132, alignment: .trailing)
            Text("Memory").frame(width: 74, alignment: .trailing)
            Color.clear.frame(width: 56, height: 1)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.Palette.textTertiary)
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(height: 28)
    }
}

private struct SystemConsumerRow: View {
    let model: MonitorModel
    let group: ProcessGroup
    let fraction: Double
    let showsSeparator: Bool
    let onShow: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            ProcessIcon(image: model.icon(for: group), kind: group.kind, size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(group.name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.Palette.textPrimary)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.Palette.textTertiary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            SystemMeterCell(fraction: fraction, value: SystemFormat.cpu(group.cpuPercent))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(width: 132)
            Text(MonitorFormat.bytes(group.memoryBytes))
                .font(.system(size: 12.5).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 74, alignment: .trailing)
            HStack(spacing: 0) {
                if model.canTerminate(group) {
                    HoverIconButton(symbol: "xmark.circle", help: String(localized: "Quit \(group.name)")) {
                        Task { await model.terminate(group, mode: .graceful) }
                    }
                }
                HoverIconButton(symbol: "chevron.right", help: String(localized: "Show in Processes"), action: onShow)
            }
            .opacity(isHovered ? 1 : 0)
            .frame(width: 56, alignment: .trailing)
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(height: 44)
        .background(isHovered ? Theme.Palette.hoverFill : .clear)
        .overlay(alignment: .top) { if showsSeparator && !isHovered { DemoRowSeparator(leading: 50) } }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
    }

    /// "14 processes", or what a lone well-known process is.
    private var subtitle: String {
        if group.processes.count > 1 { return String(localized: "\(group.processes.count) processes") }
        if let main = group.processes.first, let info = KnownProcessCatalog.info(forProcessNamed: main.name) {
            return group.kind == .critical ? String(localized: "\(info.summary) · protected") : info.summary
        }
        return group.kind == .critical ? String(localized: "Protected by macOS") : String(localized: "1 process")
    }
}

extension SystemFormat {
    /// "94%" for a process CPU figure (percent of one core).
    static func wholePercent(_ percent: Double) -> String {
        "\(Int(max(0, percent).rounded()))%"
    }

    /// "Wi‑Fi · Home", "Ethernet", "VPN", or the interface's own name.
    static func interfaceLabel(_ interface: NetworkInterfaceInfo) -> String {
        let kind: String = switch interface.kind {
        case .wifi: String(localized: "Wi‑Fi")
        case .ethernet: String(localized: "Ethernet")
        case .vpn: String(localized: "VPN")
        case .other: interface.displayName
        }
        guard let network = interface.networkName, !network.isEmpty else { return kind }
        return "\(kind) · \(network)"
    }

    /// "38 min", "1 hr, 12 min", like the battery card's remaining time.
    static func shortDuration(_ interval: TimeInterval) -> String {
        Duration.seconds(max(60, interval)).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// "38 minutes", "1 hour, 12 minutes", "6 days, 4 hours".
    static func longDuration(_ interval: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = interval >= 86_400 ? [.day, .hour] : interval >= 3600 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 2
        return formatter.string(from: max(60, interval)) ?? ""
    }
}
