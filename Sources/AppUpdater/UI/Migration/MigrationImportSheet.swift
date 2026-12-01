import AppKit
import AppUpdaterCore
import SwiftUI

/// "Missing Apps" (demo `#sheet-missing`, 600 × 560): apps from an imported list that are not on
/// this Mac, with ways to install them by hand.
///
/// Nothing is installed from here: commands are copied for Terminal (built only from validated
/// cask tokens) and App Store entries open their store page.
struct MigrationImportSheet: View {
    let result: MigrationModel.ImportResult

    @Environment(\.dismiss) private var dismiss
    @State private var copiedCommand: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            if let command = result.caskInstallCommand {
                commandBox(command)
            }
            list
            footer
        }
        .frame(width: 600, height: 560)
        .background(Theme.Palette.canvas)
        .environment(\.isOnBackdrop, false)
    }

    // MARK: Parts

    /// `.sh-head`
    private var header: some View {
        HStack(spacing: 14) {
            DemoGlyph(symbol: "square.and.arrow.down", size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text("Missing Apps")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Theme.Palette.textPrimary)
                summary
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 22, leading: 24, bottom: 14, trailing: 24))
    }

    private var summary: Text {
        let total = result.manifest.apps.count
        let missing = result.missing.count
        let file = Text(verbatim: result.fileURL.lastPathComponent).fontWeight(.medium).foregroundColor(Theme.Palette.textPrimary)
        return Text("\(missing) of \(total) apps in ") + file
            + Text(" are not on this Mac. Nothing is installed from here.")
    }

    /// `.cmd`: the cask install command with its copy button.
    private func commandBox(_ command: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "terminal")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(width: 16)
            Text(verbatim: command)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            copyButton(String(localized: "Copy Install Command"), command: command)
        }
        .padding(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 8))
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
        .padding(.horizontal, 24)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var list: some View {
        Group {
            if result.missing.isEmpty {
                ApplicationsEmptyView(
                    symbol: "checkmark.circle",
                    title: String(localized: "Everything is installed"),
                    message: String(localized: "Every app in the list is already on this Mac.")
                )
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(result.missing.enumerated()), id: \.element.id) { index, entry in
                            MigrationEntryRow(entry: entry, showsSeparator: index > 0)
                        }
                    }
                    .padding(EdgeInsets(top: 6, leading: 14, bottom: 16, trailing: 14))
                }
            }
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    /// `.sh-foot`
    private var footer: some View {
        HStack(spacing: 8) {
            Button("Show File in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([result.fileURL])
            }
            .buttonStyle(.secondary)
            Spacer(minLength: 8)
            copyButton(String(localized: "Copy brew bundle Command"), command: result.bundleCommand)
                .help(result.bundleCommand)
            Button("Done") { dismiss() }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.Palette.surface)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private func copyButton(_ title: String, command: String) -> some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            copiedCommand = command
        } label: {
            Label(copiedCommand == command ? String(localized: "Copied") : title,
                  systemImage: copiedCommand == command ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(.secondary)
        .controlSize(.small)
        .labelStyle(AppButtonLabelStyle())
    }
}

/// `.mrow`: kind glyph, name over the install hint, an App Store link when there is one, and the kind.
private struct MigrationEntryRow: View {
    let entry: MigrationEntry
    let showsSeparator: Bool

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            DemoGlyph(symbol: kindSymbol, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(detail)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .truncationMode(.middle)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let url = MigrationCommands.appStoreURL(for: entry) {
                Button("Open in App Store") { NSWorkspace.shared.open(url) }
                    .buttonStyle(.secondary)
                    .controlSize(.small)
            }
            HStack(spacing: 5) {
                Image(systemName: kindSymbol).font(.system(size: 11)).foregroundStyle(Theme.Palette.textTertiary)
                Text(kindTitle).font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
            }
            .frame(width: 92, alignment: .leading)
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
        .overlay(alignment: .top) {
            if showsSeparator, !isHovered {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.leading, 50).padding(.trailing, 8)
            }
        }
        .onHover { isHovered = $0 }
    }

    private var detail: String {
        if let token = entry.caskToken { return "brew install --cask \(token)" }
        if let id = entry.appStoreID { return "id\(id)" }
        return entry.bundleIdentifier ?? "—"
    }

    private var kindTitle: String {
        if entry.caskToken != nil { return String(localized: "Homebrew") }
        if entry.source == .appStore { return String(localized: "App Store") }
        return String(localized: "Manual")
    }

    private var kindSymbol: String {
        if entry.caskToken != nil { return "shippingbox" }
        return entry.source == .appStore ? "bag" : "hand.raised"
    }
}
