import AppKit
import MonitorCore
import SwiftUI

/// Right-hand inspector of the Processes page (demo `.inspector`, 300 pt): what the selected app is,
/// what it uses, its processes, ports and paths, with Quit / Force Quit in the footer. Shows a hint
/// while nothing is selected and an "ended" state once the process is gone.
struct ProcessInspector: View {
    static let width: CGFloat = 300

    let selection: ProcessSelection?
    let isLoading: Bool
    let icon: NSImage?
    let canTerminate: Bool
    let onClose: () -> Void
    let onQuit: () -> Void
    let onForceQuit: () -> Void

    var body: some View {
        Group {
            if isLoading || selection == nil {
                emptyState
            } else if let selection {
                if selection.isRunning {
                    running(selection)
                } else {
                    ended(selection)
                }
            }
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }

    // MARK: States

    /// `.insp-empty`.
    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "list.bullet")
                .font(.system(size: 22, weight: .light))
                .frame(width: 26, height: 26)
            Text("Select a process to see what it is, what it uses and which ports it opens.")
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.Palette.textTertiary)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func running(_ selection: ProcessSelection) -> some View {
        let item = selection.item
        return InspectorLayout {
            ProcessInspectorHero(item: item, icon: icon, isEnded: false)
            ProcessStatTiles(selection: selection)
            ProcessMembersSection(members: item.members)
                .id(selection.groupID)
            if !selection.ports.isEmpty {
                ProcessPortsSection(ports: selection.ports)
            }
            ProcessDetailsSection(group: item.group)
        } footer: {
            runningFooter(selection)
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) { Image(systemName: "xmark") }
                .buttonStyle(ProcessIconButtonStyle())
                .help(String(localized: "Close details"))
                .padding(10)
        }
    }

    private func ended(_ selection: ProcessSelection) -> some View {
        InspectorLayout {
            ProcessInspectorHero(item: selection.item, icon: icon, isEnded: true)
            VStack(spacing: 6) {
                Image(systemName: "xmark.octagon")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(width: 26, height: 26)
                Text("This process has ended")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text("It quit or was terminated. Pick another process from the list.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 30)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
        } footer: {
            Button(action: onClose) { Text("Close").frame(maxWidth: .infinity) }
                .buttonStyle(.secondary)
            InspectorHints(hints: [(["esc"], String(localized: "close"))])
        }
    }

    // MARK: Footer

    @ViewBuilder
    private func runningFooter(_ selection: ProcessSelection) -> some View {
        let group = selection.item.group
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Button(action: onQuit) { Text("Quit").frame(maxWidth: .infinity) }
                    .buttonStyle(.secondary)
                Button(action: onForceQuit) { Text("Force Quit…").fixedSize().frame(maxWidth: .infinity) }
                    .buttonStyle(.secondary(tint: Theme.Palette.danger))
            }
            .disabled(!canTerminate)
            // On the container: macOS shows no tooltip on a disabled button itself.
            .help(canTerminate ? "" : ProcessCopy.protected)
            Button {
                if let url = ProcessActions.revealURL(for: group) { ProcessActions.reveal(url) }
            } label: { Image(systemName: "arrow.up.forward.square") }
                .buttonStyle(ProcessIconButtonStyle(width: 28, height: 28))
                .disabled(ProcessActions.revealURL(for: group) == nil)
                .help(String(localized: "Reveal in Finder"))
            Button {
                if let main = group.processes.first { ProcessActions.copy(String(main.pid)) }
            } label: { Image(systemName: "doc.on.doc") }
                .buttonStyle(ProcessIconButtonStyle(width: 28, height: 28))
                .help(String(localized: "Copy PID"))
        }
        if !canTerminate {
            Text(ProcessCopy.protected)
                .font(.system(size: 11))
                .foregroundStyle(Theme.Palette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        InspectorHints(hints: [
            (["↑", "↓"], String(localized: "move")),
            (["→"], String(localized: "expand")),
            (["esc"], String(localized: "close")),
        ])
    }
}
