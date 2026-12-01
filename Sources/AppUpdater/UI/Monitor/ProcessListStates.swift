import MonitorCore
import SwiftUI

/// `.skel-row` × 8 while the first process sample is being read; rows breathe in a staggered wave.
struct ProcessSkeletonRows: View {
    private static let rowCount = 8

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<Self.rowCount, id: \.self) { index in
                SkeletonRow(index: index)
            }
        }
        .padding(.top, 4)
        .accessibilityLabel(Text("Reading processes…"))
    }
}

private struct SkeletonRow: View {
    let index: Int
    @State private var isDim = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.Palette.sunken).frame(width: 24, height: 24)
            GeometryReader { proxy in
                bar.frame(width: proxy.size.width * (0.6 - Double(index) * 0.04), height: 10)
                    .frame(maxHeight: .infinity)
            }
            .frame(height: 24)
            bar.frame(width: 80, height: 10)
            bar.frame(width: 60, height: 10)
        }
        .padding(.leading, 38)
        .padding(.trailing, 16)
        .frame(height: 44)
        .opacity(isDim ? 0.5 : 1)
        .onAppear {
            let breathe = Animation.easeInOut(duration: 0.7).repeatForever(autoreverses: true) // perf-guard: allow (loading placeholder only, no samples yet)
            withAnimation(breathe.delay(Double(index) * 0.08)) { isDim = true }
        }
    }

    private var bar: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.sunken)
    }
}

/// `.empty`: nothing matches the filters, or nothing matches the search term.
struct ProcessEmptyResults: View {
    let isNarrowed: Bool
    let search: String
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: isNarrowed ? "line.3.horizontal.decrease" : "magnifyingglass")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(width: 28, height: 28)
                .padding(.bottom, 4)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 8)
            if isNarrowed {
                Button("Clear Filters", action: onClear)
                    .buttonStyle(.secondary)
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 72)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if isNarrowed || term.isEmpty { return String(localized: "No processes match") }
        return String(localized: "No processes match “\(term)”")
    }

    private var message: String {
        isNarrowed
            ? String(localized: "Filters hide every process. Clear them or try another search term.")
            : String(localized: "Try a name, a PID like 812, or a port like :3000.")
    }
}

/// Right-click menu of a group row (demo `.menu`).
struct ProcessGroupMenu: View {
    let model: MonitorModel
    let group: ProcessGroup
    let actions: ProcessListActions

    var body: some View {
        if model.canTerminate(group) {
            Button("Quit", systemImage: "xmark.circle") { actions.quit(group) }
            Button("Force Quit…", systemImage: "bolt") { actions.forceQuit(group) }
            Divider()
        }
        Button("Show Details", systemImage: "sidebar.right") { actions.select(group.id) }
        if let url = ProcessActions.revealURL(for: group) {
            Button("Show in Finder", systemImage: "folder") { ProcessActions.reveal(url) }
        }
        if let main = group.processes.first {
            Button("Copy PID", systemImage: "doc.on.doc") { ProcessActions.copy(String(main.pid)) }
        }
        if let bundleID = group.bundleIdentifier {
            Button("Copy Bundle Identifier", systemImage: "doc.on.doc") { ProcessActions.copy(bundleID) }
        }
    }
}

/// Right-click menu of a member row.
struct ProcessMemberMenu: View {
    let model: MonitorModel
    let process: ProcessSnapshot
    let actions: ProcessListActions

    var body: some View {
        if model.canTerminate(process) {
            Button("Quit", systemImage: "xmark.circle") { actions.quitMember(process) }
            Button("Force Quit", systemImage: "bolt") { actions.forceQuitMember(process) }
            Divider()
        }
        Button("Copy PID", systemImage: "doc.on.doc") { ProcessActions.copy(String(process.pid)) }
    }
}
