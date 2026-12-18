import MaintenanceCore
import SwiftUI

/// The page's toolbar controls, which change with the state like the demo's `data-only` items.
struct CleanupToolbar: View {
    let model: CleanupModel
    @Binding var search: String
    @Binding var showsInspector: Bool
    @State private var showsHistory = false

    var body: some View {
        // One stable container so the history sheet survives state changes behind it.
        HStack(spacing: 6) { items }
            .sheet(isPresented: $showsHistory) { CleanupHistorySheet(model: model) }
    }

    @ViewBuilder
    private var items: some View {
        switch model.state {
        case .idle, .failed:
            historyButton
            Button(action: model.startScan) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                    Text("Scan")
                    ToolbarKeyCap(keys: "↩", isOnAccent: true)
                }
            }
            .buttonStyle(.primary)
            .keyboardShortcut(.defaultAction)
        case .scanning:
            Button(action: model.cancel) {
                HStack(spacing: 6) {
                    Text("Cancel")
                    ToolbarKeyCap(keys: "esc")
                }
            }
            .buttonStyle(.secondary)
            .keyboardShortcut(.cancelAction)
        case .ready(let report) where !report.groups.isEmpty:
            Text("Scanned \(RelativeDay.relative(report.scannedAt))")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
                .lineLimit(1)
                .padding(.trailing, 6)
            GlassSearchField(prompt: String(localized: "Search cleanup items"), text: $search)
            historyButton
            rescanButton
            Button { showsInspector.toggle() } label: { Image(systemName: "sidebar.right") }
                .buttonStyle(IconButtonStyle())
                .keyboardShortcut("i", modifiers: [.option, .command])
                .help(showsInspector ? "Hide inspector (⌥⌘I)" : "Show inspector (⌥⌘I)")
                .padding(.leading, 4)
        case .ready, .finished:
            historyButton
            rescanButton
        case .cleaning:
            EmptyView()
        }
    }

    private var historyButton: some View {
        Button { showsHistory = true } label: { Image(systemName: "clock.arrow.circlepath") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("y", modifiers: .command)
            .help("Cleanup History (⌘Y)")
    }

    private var rescanButton: some View {
        Button(action: model.startScan) { Image(systemName: "arrow.clockwise") }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut("r", modifiers: .command)
            .help("Rescan (⌘R)")
    }
}

/// `.btn kbd`: key cap inside a button; white on the accent.
struct ToolbarKeyCap: View {
    let keys: String
    var isOnAccent = false

    var body: some View {
        if isOnAccent {
            Text(verbatim: keys)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.Palette.onAccent)
                .padding(.horizontal, 4)
                .frame(minWidth: 18, minHeight: 18)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.18)))
                .padding(.leading, 2)
        } else {
            Kbd(keys: keys).padding(.leading, 2)
        }
    }
}

extension RelativeDay {
    /// "2 minutes ago", "yesterday".
    static func relative(_ date: Date) -> String {
        date.formatted(.relative(presentation: .named))
    }
}
