import MonitorCore
import SwiftUI

/// Demo `.cols`: `12px 24px minmax(0, 1fr) 74px 84px 64px 62px 44px 52px`, gap 8, padding 0 12 0 16.
enum ProcessListMetrics {
    static let disclosure: CGFloat = 12
    static let icon: CGFloat = 24
    static let ports: CGFloat = 74
    static let cpu: CGFloat = 84
    static let memory: CGFloat = 64
    static let network: CGFloat = 62
    static let threads: CGFloat = 44
    static let actions: CGFloat = 52
    static let gap: CGFloat = 8
    static let leading: CGFloat = 16
    static let trailing: CGFloat = 12
    static let rowHeight: CGFloat = 44
    static let memberHeight: CGFloat = 28
    /// `.prow + .prow::before { left: 78px; right: 12px }`.
    static let separatorInset: CGFloat = 78
    /// `.mrow::after { left: 41px }`: the tree line of expanded members.
    static let treeLine: CGFloat = 41
    /// CPU bar is full at one fully used core.
    static let cpuBarScale: Double = 100
}

/// `.prow`: one app or standalone process. Clicking selects it (opens the inspector); the chevron
/// expands its member processes; quit actions appear on hover and on the selected row.
struct ProcessGroupRow: View {
    let item: ProcessListItem
    let icon: NSImage?
    let sortKey: ProcessSortKey
    let isExpanded: Bool
    let isSelected: Bool
    let isHovered: Bool
    let showsSeparator: Bool
    let canTerminate: Bool
    let onHover: (Bool) -> Void
    let onToggle: () -> Void
    let onSelect: () -> Void
    let onQuit: () -> Void
    let onForceQuit: () -> Void

    private var group: ProcessGroup { item.group }

    var body: some View {
        HStack(spacing: ProcessListMetrics.gap) {
            disclosure.frame(width: ProcessListMetrics.disclosure)
            ProcessAppIcon(image: icon, kind: group.kind, size: ProcessListMetrics.icon)
            nameColumn.frame(maxWidth: .infinity, alignment: .leading)
            ProcessPortChips(ports: item.ports).frame(width: ProcessListMetrics.ports, alignment: .leading)
            ProcessCPUCell(percent: item.cpuPercent, isSelected: isSelected)
                .frame(width: ProcessListMetrics.cpu, alignment: .trailing)
            ProcessNumberCell(text: MonitorFormat.bytes(item.memoryBytes), isSorted: sortKey == .memory)
                .frame(width: ProcessListMetrics.memory, alignment: .trailing)
            ProcessNetworkCell(rate: item.memberNetwork.isEmpty ? nil : item.network, isSorted: sortKey == .network)
                .frame(width: ProcessListMetrics.network, alignment: .trailing)
            ProcessNumberCell(text: "\(item.threadCount)", isSorted: sortKey == .threads)
                .frame(width: ProcessListMetrics.threads, alignment: .trailing)
            actions.frame(width: ProcessListMetrics.actions, alignment: .trailing)
        }
        .padding(.leading, ProcessListMetrics.leading)
        .padding(.trailing, ProcessListMetrics.trailing)
        .frame(height: ProcessListMetrics.rowHeight)
        .background(isSelected ? Theme.Palette.selectionFill : (isHovered ? Theme.Palette.hoverFill : Color.clear))
        .overlay {
            if isSelected { Rectangle().strokeBorder(Theme.Palette.focusRing, lineWidth: 1.5) }
        }
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5)
                    .padding(.leading, ProcessListMetrics.separatorInset)
                    .padding(.trailing, ProcessListMetrics.trailing)
            }
        }
        .contentShape(Rectangle())
        .onHover(perform: onHover)
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: Text("Show details"), onSelect)
        .accessibilityAction(named: Text("Quit"), onQuit)
    }

    @ViewBuilder
    private var disclosure: some View {
        if item.members.count > 1 {
            Button(action: onToggle) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 14, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isExpanded ? String(localized: "Hide processes") : String(localized: "Show processes"))
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private var nameColumn: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(group.name)
                .font(icon == nil
                      ? .system(size: 12.5, weight: .medium, design: .monospaced)
                      : .system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            HStack(spacing: 5) {
                ProcessKindTag(kind: group.kind)
                Text(item.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 0) {
            Button(action: onQuit) { Image(systemName: "xmark.circle") }
                .buttonStyle(ProcessIconButtonStyle())
                .help(canTerminate ? String(localized: "Quit") : ProcessCopy.protected)
            Button(action: onForceQuit) { Image(systemName: "bolt") }
                .buttonStyle(ProcessIconButtonStyle(isDanger: true))
                .help(canTerminate ? String(localized: "Force Quit…") : ProcessCopy.protected)
        }
        .disabled(!canTerminate)
        .opacity(isHovered || isSelected ? 1 : 0)
    }
}

/// `.mrow`: a member process inside an expanded group, on a tree line.
struct ProcessMemberRow: View {
    let process: ProcessSnapshot
    /// Nil until the process has a network reading.
    var network: NetworkThroughput?
    let isLast: Bool
    let canTerminate: Bool
    let onQuit: () -> Void
    let onForceQuit: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: ProcessListMetrics.gap) {
            Color.clear.frame(width: ProcessListMetrics.disclosure + ProcessListMetrics.gap + ProcessListMetrics.icon, height: 1)
            HStack(spacing: 8) {
                Text(verbatim: "\(process.pid)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(width: 40, alignment: .leading)
                Text(process.name)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: ProcessListMetrics.ports, height: 1)
            ProcessNumberCell(text: MonitorFormat.cpuDecimal(process.cpuPercent), isSorted: false)
                .frame(width: ProcessListMetrics.cpu, alignment: .trailing)
            ProcessNumberCell(text: MonitorFormat.bytes(process.memoryBytes), isSorted: false)
                .frame(width: ProcessListMetrics.memory, alignment: .trailing)
            ProcessNetworkCell(rate: network, isSorted: false)
                .frame(width: ProcessListMetrics.network, alignment: .trailing)
            ProcessNumberCell(text: "\(process.threadCount)", isSorted: false)
                .frame(width: ProcessListMetrics.threads, alignment: .trailing)
            actions.frame(width: ProcessListMetrics.actions, alignment: .trailing)
        }
        .padding(.leading, ProcessListMetrics.leading)
        .padding(.trailing, ProcessListMetrics.trailing)
        .frame(height: ProcessListMetrics.memberHeight)
        .background(isHovered ? Theme.Palette.hoverFill : Color.clear)
        .overlay(alignment: .topLeading) {
            Rectangle()
                .fill(Theme.Palette.hairlineStrong)
                .frame(width: 0.5, height: isLast ? ProcessListMetrics.memberHeight / 2 : ProcessListMetrics.memberHeight)
                .offset(x: ProcessListMetrics.treeLine)
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        HStack(spacing: 0) {
            Button(action: onQuit) { Image(systemName: "xmark.circle") }
                .buttonStyle(ProcessIconButtonStyle(width: 22, height: 20, symbolSize: 13))
                .help(String(localized: "Quit \(process.name)"))
            Button(action: onForceQuit) { Image(systemName: "bolt") }
                .buttonStyle(ProcessIconButtonStyle(width: 22, height: 20, symbolSize: 13, isDanger: true))
                .help(String(localized: "Force Quit"))
        }
        .disabled(!canTerminate)
        .opacity(isHovered ? 1 : 0)
    }
}

/// `.num`: 12 pt right-aligned value; the sorted column reads in the primary label.
struct ProcessNumberCell: View {
    let text: String
    let isSorted: Bool

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 12).monospacedDigit())
            .foregroundStyle(isSorted ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            .lineLimit(1)
    }
}

/// Combined in + out rate; a quiet dash while idle or not read yet (`.num.idle`).
struct ProcessNetworkCell: View {
    let rate: NetworkThroughput?
    let isSorted: Bool

    /// Below this a process counts as idle (a few keep-alive bytes per second).
    private static let idleThreshold: Double = 1_000

    var body: some View {
        let total = rate?.bytesPerSecond ?? 0
        let isActive = total >= Self.idleThreshold
        Text(verbatim: isActive ? MonitorFormat.rate(total) : "—")
            .font(.system(size: 12).monospacedDigit())
            .foregroundStyle(isActive ? (isSorted ? Theme.Palette.textPrimary : Theme.Palette.textSecondary) : Theme.Palette.textTertiary)
            .lineLimit(1)
            .help(rate.map(MonitorFormat.networkHelp) ?? String(localized: "Idle"))
    }
}

/// `.cpu-c`: a 28 × 4 meter and the percent. The meter is neutral (accent when selected) and turns
/// amber or red only for a hot process.
struct ProcessCPUCell: View {
    let percent: Double
    let isSelected: Bool

    private static let meterWidth: CGFloat = 28

    var body: some View {
        let fraction = min(max(percent / ProcessListMetrics.cpuBarScale, 0), 1)
        HStack(spacing: 7) {
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Palette.track)
                Capsule().fill(tint(fraction)).frame(width: Self.meterWidth * fraction)
            }
            .frame(width: Self.meterWidth, height: 4)
            .accessibilityHidden(true)
            Text(verbatim: MonitorFormat.cpuDecimal(percent))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .frame(width: 40, alignment: .trailing)
        }
    }

    private func tint(_ fraction: Double) -> Color {
        if fraction >= 0.85 { return Theme.Palette.danger }
        if fraction >= 0.6 { return Theme.Palette.warning }
        return isSelected ? Theme.Palette.brand : Theme.Palette.textSecondary
    }
}
