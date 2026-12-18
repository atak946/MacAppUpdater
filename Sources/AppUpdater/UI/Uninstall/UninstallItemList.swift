import AppKit
import AppUpdaterCore
import SwiftUI

/// `.sh-body`: the app bundle, exact matches, then "possible matches" (unchecked by default), each
/// group under a header with a select-all checkbox, the count and what the selection frees.
struct UninstallItemList: View {
    let plan: UninstallPlan
    @Binding var selection: Set<URL>
    let isDisabled: Bool
    /// Real icon for the app bundle row.
    var appIcon: NSImage?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                group(String(localized: "Application"), items: [plan.bundle])
                let exact = plan.leftovers.filter { $0.confidence == .exact }
                if !exact.isEmpty {
                    group(String(localized: "Related files"), items: exact)
                }
                let possible = plan.leftovers.filter { $0.confidence == .possible }
                if !possible.isEmpty {
                    group(
                        String(localized: "Possible matches"),
                        items: possible,
                        footer: String(localized: "Named after the app, not its identifier. Review before selecting.")
                    )
                }
            }
            .padding(EdgeInsets(top: 6, leading: 14, bottom: 16, trailing: 14))
        }
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .disabled(isDisabled)
    }

    /// `.ug`
    private func group(_ title: String, items: [LeftoverItem], footer: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            groupHeader(title, items: items)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                UninstallItemRow(
                    item: item,
                    icon: item.kind == .appBundle ? appIcon : nil,
                    showsSeparator: index > 0,
                    isOn: binding(for: item.url)
                )
            }
            if let footer {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .padding(.leading, 40)
                    .padding(.trailing, 8)
                    .padding(.top, 2)
            }
        }
        .padding(.top, 8)
    }

    /// `.sec-h`: select-all checkbox · title · count · selected size (or "None selected").
    private func groupHeader(_ title: String, items: [LeftoverItem]) -> some View {
        let urls = Set(items.map(\.url))
        let chosen = items.filter { selection.contains($0.url) }
        let selectedBytes = chosen.reduce(Int64(0)) { $0 + $1.sizeInBytes }
        return HStack(spacing: 10) {
            UninstallCheckbox(state: checkState(selected: chosen.count, of: items.count)) {
                let isAll = urls.isSubset(of: selection)
                selection = isAll ? selection.subtracting(urls) : selection.union(urls)
            }
            .accessibilityLabel(Text("Select all \(title)"))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(verbatim: "\(items.count)")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.Palette.textTertiary)
            Spacer(minLength: 8)
            Text(chosen.isEmpty ? String(localized: "None selected") : CleanupFormat.preciseBytes(selectedBytes))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .contentTransition(.numericText())
        }
        .padding(.leading, 8)
        .padding(.trailing, 8)
        .frame(height: 30)
    }

    private func checkState(selected: Int, of total: Int) -> UninstallCheckbox.CheckState {
        if selected == 0 { return .off }
        return selected == total ? .on : .mixed
    }

    private func binding(for url: URL) -> Binding<Bool> {
        Binding(
            get: { selection.contains(url) },
            set: { isOn in selection = isOn ? selection.union([url]) : selection.subtracting([url]) }
        )
    }
}

/// `.lrow`: checkbox, 20 pt glyph (or the app icon), name over the `~/…` path, size, reveal on hover.
private struct UninstallItemRow: View {
    let item: LeftoverItem
    let icon: NSImage?
    let showsSeparator: Bool
    @Binding var isOn: Bool

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            UninstallCheckbox(state: isOn ? .on : .off) { isOn.toggle() }
                .accessibilityLabel(Text(title))
            glyph.frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                Text(displayPath)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .truncationMode(.tail)
                    .help(item.url.path)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(CleanupFormat.preciseBytes(item.sizeInBytes))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 70, alignment: .trailing)
            Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(AppRowIconButtonStyle())
            .help("Show in Finder")
            .opacity(isHovered ? 1 : 0)
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
        .overlay(alignment: .top) {
            if showsSeparator, !isHovered {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.leading, 64).padding(.trailing, 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { isOn.toggle() }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
        }
    }

    private var title: String {
        item.kind == .appBundle ? item.url.lastPathComponent : item.kind.displayName
    }

    private var displayPath: String {
        (item.url.path as NSString).abbreviatingWithTildeInPath
    }

    @ViewBuilder
    private var glyph: some View {
        if let icon {
            Image(nsImage: icon).resizable().interpolation(.high).accessibilityHidden(true)
        } else {
            Image(systemName: isFile ? "doc" : "folder")
                .font(.system(size: 14))
                .foregroundStyle(item.confidence == .possible ? Theme.Palette.warning : Theme.Palette.textSecondary)
                .accessibilityHidden(true)
        }
    }

    private var isFile: Bool {
        switch item.kind {
        case .preferences, .byHostPreferences, .launchAgent, .launchDaemon: true
        default: false
        }
    }
}

/// `.chk`: 15 pt Mac checkbox; accent-filled with a white check (or dash when mixed).
struct UninstallCheckbox: View {
    enum CheckState { case off, on, mixed }

    let state: CheckState
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        Button(action: action) {
            ZStack {
                shape.fill(state == .off ? Theme.Palette.control : Theme.Palette.brand)
                shape.strokeBorder(state == .off ? Theme.Palette.hairlineStrong : Color.clear, lineWidth: 0.5)
                switch state {
                case .on: Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                case .mixed: Capsule().fill(Color.white).frame(width: 7, height: 1.75)
                case .off: EmptyView()
                }
            }
            .frame(width: 15, height: 15)
            .shadow(color: .black.opacity(state == .off ? 0.08 : 0), radius: 0.5, y: 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(state == .on ? .isSelected : [])
    }
}

/// Mac-style checkbox toggle style, kept for callers that use a `Toggle`.
struct UninstallCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            UninstallCheckbox(state: configuration.isOn ? .on : .off) { configuration.isOn.toggle() }
            configuration.label
        }
    }
}
