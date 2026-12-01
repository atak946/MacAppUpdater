import AppKit
import MaintenanceCore
import SwiftUI

/// `.card` with `.li-msg` and `.li` rows: where "Open at Login" apps live and a link to System Settings.
struct StartupLoginItemsCard: View {
    let model: StartupModel

    var body: some View {
        VStack(spacing: 0) {
            messageRow
            if let items = model.loginItems {
                ForEach(items) { item in
                    StartupLoginItemRow(item: item, icon: NSWorkspace.shared.icon(forFile: item.url.path)) {
                        NSWorkspace.shared.activateFileViewerSelecting([item.url])
                    }
                }
            }
        }
        .demoCard()
    }

    private var messageRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.checkmark")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Open Login Items Settings") { model.openLoginItemsSettings() }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var message: String {
        if model.loginItems != nil {
            return String(localized: "These apps are registered to open at login. Manage them in System Settings.")
        }
        return String(localized: "macOS keeps the list of apps that open at login private. They aren’t shown here — review and switch them off in System Settings.")
    }
}

/// `.li`: 44 pt row with a 24 pt icon, name over the mono path and a reveal button on hover.
private struct StartupLoginItemRow: View {
    let item: BackgroundLoginItem
    let icon: NSImage
    let onReveal: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.Palette.textPrimary)
                Text(verbatim: item.url.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .truncationMode(.middle)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            HoverIconButton(symbol: "arrow.up.forward.square", help: String(localized: "Reveal in Finder"), action: onReveal)
                .opacity(isHovered ? 1 : 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(isHovered ? Theme.Palette.hoverFill : .clear)
        .overlay(alignment: .top) { DemoRowSeparator(leading: 50) }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }
}
