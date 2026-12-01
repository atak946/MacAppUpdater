import AppKit
import MonitorCore
import SwiftUI

// MARK: - Actions

/// Finder and pasteboard helpers shared by the Processes list menus and the inspector.
@MainActor
enum ProcessActions {
    /// Bundle for apps, executable otherwise.
    static func revealURL(for group: ProcessGroup) -> URL? {
        if let bundleURL = group.bundleURL { return bundleURL }
        return group.processes.first?.executablePath.map { URL(fileURLWithPath: $0) }
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// Short user names for uids, cached because `getpwuid` touches Directory Services.
@MainActor
enum UserNames {
    private static var cache: [UInt32: String] = [:]

    /// Renders name the demo user instead of whoever runs the renderer.
    static func preset(_ uid: UInt32, as name: String) { cache[uid] = name }

    static func name(for uid: UInt32) -> String {
        if let cached = cache[uid] { return cached }
        let name = getpwuid(uid).flatMap { String(validatingCString: $0.pointee.pw_name) } ?? "\(uid)"
        cache[uid] = name
        return name
    }
}

// MARK: - Hero

/// `.pi-hero`: 56 pt icon, name, bundle id, kind / user pills and the catalog summary.
struct ProcessInspectorHero: View {
    let item: ProcessListItem
    let icon: NSImage?
    let isEnded: Bool

    private var group: ProcessGroup { item.group }

    var body: some View {
        VStack(spacing: 0) {
            ProcessAppIcon(image: icon, kind: group.kind, size: 56)
                .opacity(isEnded ? 0.45 : 1)
                .padding(.bottom, 10)
            Text(group.name)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            if let bundleID = group.bundleIdentifier {
                Text(verbatim: bundleID)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .padding(.top, 2)
            }
            HStack(spacing: 5) {
                kindPill
                if let main = group.processes.first {
                    ProcessPill(title: UserNames.name(for: main.userID), symbol: "person")
                }
                if isEnded {
                    ProcessPill(title: String(localized: "Ended"), symbol: "xmark.octagon", style: .red)
                }
            }
            .padding(.top, 9)
            if let summary {
                Text(summary)
                    .font(.system(size: 12))
                    .lineSpacing(2.5)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 9)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var kindPill: some View {
        switch group.kind {
        case .critical: ProcessPill(title: String(localized: "Critical"), symbol: "lock", style: .amber)
        case .system: ProcessPill(title: String(localized: "System"), symbol: "gearshape")
        case .user:
            if item.category == .apps {
                ProcessPill(title: String(localized: "App"), symbol: "a.square")
            } else {
                ProcessPill(title: String(localized: "Background"), symbol: "terminal")
            }
        }
    }

    /// Catalog description of the main process, localized through the string catalog.
    private var summary: String? {
        guard let main = group.processes.first, let info = KnownProcessCatalog.info(forProcessNamed: main.name) else {
            return nil
        }
        return String(localized: String.LocalizationValue(info.summary))
    }
}

// MARK: - Stats

/// `.stiles`: six sunken tiles, CPU and memory with a 26 pt sparkline.
struct ProcessStatTiles: View {
    let selection: ProcessSelection

    private var item: ProcessListItem { selection.item }

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                tile(String(localized: "CPU"), "cpu", MonitorFormat.cpuDecimal(item.cpuPercent),
                     spark: ProcessSparkline(values: selection.cpuHistory.values, isNeutral: false))
                tile(String(localized: "Memory"), "memorychip", MonitorFormat.bytes(item.memoryBytes),
                     spark: ProcessSparkline(values: selection.memoryHistory.values, isNeutral: true))
            }
            GridRow {
                tile(String(localized: "Threads"), "point.3.connected.trianglepath.dotted", "\(item.threadCount)")
                tile(String(localized: "Processes"), "square.stack.3d.up", "\(item.members.count)")
            }
            GridRow {
                tile(String(localized: "In"), "arrow.down", networkValue(\.bytesInPerSecond))
                tile(String(localized: "Out"), "arrow.up", networkValue(\.bytesOutPerSecond))
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 16)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    /// A dash until a member has a network reading.
    private func networkValue(_ direction: KeyPath<NetworkThroughput, Double>) -> String {
        item.memberNetwork.isEmpty ? "—" : MonitorFormat.rate(item.network[keyPath: direction])
    }

    private func tile(_ title: String, _ symbol: String, _ value: String, spark: ProcessSparkline? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
                Text(title)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Theme.Palette.textTertiary)
            Text(verbatim: value)
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .tracking(-0.15)
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .padding(.top, 2)
            if let spark {
                spark.frame(height: 26).padding(.top, 6)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
        .accessibilityElement(children: .combine)
    }
}

/// `.sp`: straight-segment sparkline over a faint fill; accent for CPU, neutral for memory.
struct ProcessSparkline: View, Equatable {
    let values: [Double]
    let isNeutral: Bool

    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let top = max((values.max() ?? 0) * 1.25, 0.0001)
            let points = AreaChartGeometry.points(
                values: values, capacity: ProcessSelection.historyCapacity, yMax: top, in: size
            )
            guard let first = points.first, let last = points.last else { return }
            var line = Path()
            line.addLines(points)
            var area = line
            area.addLine(to: CGPoint(x: last.x, y: size.height))
            area.addLine(to: CGPoint(x: first.x, y: size.height))
            area.closeSubpath()
            let tint = isNeutral ? Theme.Palette.textSecondary : Theme.Palette.brand
            context.fill(area, with: .color(tint.opacity(isNeutral ? 0.1 : 0.12)))
            context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 1.25, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Members

/// `.insp-sec` + `.mt`: the first six processes of the group, "Show all n" for the rest.
struct ProcessMembersSection: View {
    let members: [ProcessSnapshot]

    @State private var showsAll = false

    private static let previewCount = 6

    var body: some View {
        ProcessInspectorSection(title: String(localized: "Processes"), count: members.count) {
            VStack(spacing: 0) {
                row(pid: String(localized: "PID"), name: String(localized: "Name"),
                    cpu: String(localized: "CPU"), memory: String(localized: "Memory"), isHeader: true)
                ForEach(showsAll ? members : Array(members.prefix(Self.previewCount))) { process in
                    row(pid: "\(process.pid)", name: process.name, cpu: MonitorFormat.cpuDecimal(process.cpuPercent),
                        memory: MonitorFormat.bytes(process.memoryBytes), isHeader: false)
                }
                if !showsAll, members.count > Self.previewCount {
                    Button { showsAll = true } label: {
                        Text("Show all \(members.count)")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.Palette.brand)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                }
            }
        }
    }

    private func row(pid: String, name: String, cpu: String, memory: String, isHeader: Bool) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: pid)
                .font(isHeader ? .system(size: 10.5, weight: .semibold) : .system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(width: 44, alignment: .leading)
            Text(verbatim: name)
                .foregroundStyle(isHeader ? Theme.Palette.textTertiary : Theme.Palette.textPrimary)
                .lineLimit(1)
                .padding(.trailing, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(isHeader ? "" : name)
            Text(verbatim: cpu).frame(minWidth: 38, alignment: .trailing)
            Text(verbatim: memory).frame(minWidth: 58, alignment: .trailing)
        }
        .font(isHeader ? .system(size: 10.5, weight: .semibold) : .system(size: 11.5).monospacedDigit())
        .foregroundStyle(isHeader ? Theme.Palette.textTertiary : Theme.Palette.textSecondary)
        .padding(.top, isHeader ? 0 : 4)
        .padding(.bottom, isHeader ? 5 : 4)
        .overlay(alignment: .top) {
            if !isHeader { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        }
    }
}

// MARK: - Ports

/// "Listening ports": `.pchip` ":5173 TCP" for every listening socket of the group.
struct ProcessPortsSection: View {
    let ports: [ListeningPort]

    var body: some View {
        ProcessInspectorSection(title: String(localized: "Listening ports"), count: ports.count) {
            ProcessFlowLayout(spacing: 5, lineSpacing: 5) {
                ForEach(ports) { port in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: ":\(port.port)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.Palette.textPrimary)
                        Text(verbatim: port.transport)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.Palette.textTertiary)
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.Palette.sunken))
                    .help(String(localized: "Listening on \(port.address) (PID \(Int(port.pid)))"))
                }
            }
        }
    }
}

// MARK: - Details

/// "Details": PID, parent, user, start and uptime, then the executable and bundle paths.
struct ProcessDetailsSection: View {
    let group: ProcessGroup

    var body: some View {
        ProcessInspectorSection(title: String(localized: "Details")) {
            VStack(alignment: .leading, spacing: 0) {
                if let main = group.processes.first {
                    VStack(spacing: 7) {
                        fact(String(localized: "PID"), "\(main.pid)")
                        fact(String(localized: "Parent PID"), "\(main.parentPID)")
                        fact(String(localized: "User"), UserNames.name(for: main.userID))
                        if let start = main.startDate {
                            fact(String(localized: "Started"), start.formatted(date: .abbreviated, time: .shortened))
                            fact(String(localized: "Running for"), MonitorFormat.duration(Date().timeIntervalSince(start)))
                        }
                    }
                    if let path = main.executablePath {
                        pathRow(String(localized: "Executable"), path)
                    }
                }
                if let bundleURL = group.bundleURL {
                    pathRow(String(localized: "Bundle"), bundleURL.path)
                }
            }
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).foregroundStyle(Theme.Palette.textSecondary)
            Spacer(minLength: 0)
            Text(verbatim: value)
                .foregroundStyle(Theme.Palette.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .textSelection(.enabled)
        }
        .font(.system(size: 12))
    }

    /// `.path-row`.
    private func pathRow(_ label: String, _ path: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                Spacer(minLength: 8)
                Button { ProcessActions.reveal(URL(fileURLWithPath: path)) } label: {
                    Image(systemName: "arrow.up.forward.square")
                }
                .buttonStyle(ProcessIconButtonStyle(width: 22, height: 20, symbolSize: 13))
                .help(String(localized: "Reveal in Finder"))
            }
            Text(verbatim: path)
                .font(.system(size: 10.5, design: .monospaced))
                .lineSpacing(4)
                .foregroundStyle(Theme.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(.top, 10)
    }
}

// MARK: - Section chrome

/// `.insp-sec`: hairline above, 12 pt semibold title with a quiet count, then the content.
struct ProcessInspectorSection<Content: View>: View {
    let title: String
    var count: Int?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                Spacer(minLength: 0)
                if let count {
                    Text(verbatim: "\(count)").font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
                }
            }
            content
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}
