import AppKit
import MonitorCore
import SwiftUI

/// The alert shown over the Processes page (demo `.veil` + `.dialog`).
enum ProcessDialog: Equatable {
    /// Confirm before force quitting a group.
    case forceQuit(ProcessGroup)
    /// A quit failed; `group` offers Force Quit… when it is known and can be terminated.
    case quitFailed(group: ProcessGroup?, message: String)
}

/// Dimmed veil with a 280 pt glass dialog 120 pt from the top, like the demo's alert sheet.
struct ProcessDialogOverlay: View {
    let dialog: ProcessDialog
    let icon: NSImage?
    let canForceQuit: Bool
    let onDismiss: () -> Void
    let onForceQuit: (ProcessGroup) -> Void
    let onAskForceQuit: (ProcessGroup) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            ProcessPalette.dim
                .contentShape(Rectangle())
                .onTapGesture {}
            card.padding(.top, 120)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(spacing: 0) {
            media.padding(.bottom, 10)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.system(size: 11.5))
                .lineSpacing(2.5)
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
                .padding(.bottom, 14)
            buttons
            if case .forceQuit = dialog {
                Text("Try Quit first — it lets the app save.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .padding(.top, 10)
            }
        }
        .padding(EdgeInsets(top: 20, leading: 16, bottom: 16, trailing: 16))
        .frame(width: 280)
        .background(shape.fill(.regularMaterial))
        .background(shape.fill(Theme.Palette.glass))
        .overlay(shape.strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5))
        .shadow(color: Theme.Palette.floatingShadow, radius: 18, y: 12) // perf-guard: allow (static alert, not sample-driven)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder
    private var media: some View {
        if let group {
            ProcessAppIcon(image: icon, kind: group.kind, size: 56)
        } else {
            DemoGlyph(symbol: "exclamationmark.triangle", size: 56)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch dialog {
        case .forceQuit(let group):
            HStack(spacing: 8) {
                Button(action: onDismiss) { Text("Cancel").frame(maxWidth: .infinity) }
                    .buttonStyle(.secondary)
                Button { onForceQuit(group) } label: { Text("Force Quit").frame(maxWidth: .infinity) }
                    .buttonStyle(.primary(tint: Theme.Palette.danger))
            }
        case .quitFailed(let group, _):
            HStack(spacing: 8) {
                Button(action: onDismiss) { Text("OK").frame(maxWidth: .infinity) }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.defaultAction)
                if let group, canForceQuit {
                    Button { onAskForceQuit(group) } label: { Text("Force Quit…").frame(maxWidth: .infinity) }
                        .buttonStyle(.secondary(tint: Theme.Palette.danger))
                }
            }
        }
    }

    private var group: ProcessGroup? {
        switch dialog {
        case .forceQuit(let group): group
        case .quitFailed(let group, _): group
        }
    }

    private var title: String {
        switch dialog {
        case .forceQuit(let group): String(localized: "Force quit \(group.name)?")
        case .quitFailed(let group?, _): String(localized: "Couldn’t quit \(group.name)")
        case .quitFailed(nil, _): String(localized: "Couldn't quit")
        }
    }

    private var message: String {
        switch dialog {
        case .forceQuit(let group):
            let lost = String(localized: "Unsaved changes will be lost.")
            let helpers = group.processes.count - 1
            guard helpers > 0 else { return lost }
            return lost + " " + String(localized: "\(group.name) and its \(helpers) helper processes stop immediately.")
        case .quitFailed(_, let message):
            return message
        }
    }
}
