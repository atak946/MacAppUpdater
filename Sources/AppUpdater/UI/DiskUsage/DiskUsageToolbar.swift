import MaintenanceCore
import SwiftUI

/// Disk Usage's window toolbar (demo `#page-disk .toolbar`): the path "Macintosh HD › Users › Home"
/// right after back/forward, then search, rescan ⌘R and Choose Folder… on the right.
struct DiskUsageToolbar: View {
    let model: DiskUsageModel
    @Binding var searchText: String

    var body: some View {
        HStack(spacing: 6) {
            if model.state == .loaded {
                DiskUsagePath(scanRoot: model.scanRoot, trail: model.trail, onSelect: model.goTo(index:))
                    .padding(.leading, 6)
            }
            Spacer(minLength: 6)
            if model.state == .loaded, let current = model.current {
                GlassSearchField(prompt: searchPrompt(current), text: $searchText)
                rescanButton(current)
            }
            Button(String(localized: "Choose Folder…"), action: model.chooseFolder)
                .buttonStyle(.secondary)
                .disabled(model.isScanning)
        }
        // Takes the whole free width of the top bar, so the path sits on the left like the demo.
        .frame(maxWidth: .infinity)
        .layoutPriority(1)
    }

    private func searchPrompt(_ current: DiskUsageNode) -> String {
        let name = DiskUsageStyle.folderTitle(current, isScanRoot: model.trail.count < 2)
        return String(localized: "Search \(name)")
    }

    /// At the scanned folder it scans everything again; deeper down it re-measures just the folder on screen.
    /// ⌘R belongs to the selection bar's Reveal while rows are checked.
    private func rescanButton(_ current: DiskUsageNode) -> some View {
        let isNested = model.trail.count > 1
        return Button {
            if isNested {
                Task { await model.rescan(current) }
            } else {
                model.scan()
            }
        } label: {
            if model.isRescanning(current) {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: "arrow.clockwise")
            }
        }
        .buttonStyle(IconButtonStyle())
        .disabled(model.isRescanning(current))
        .keyboardShortcut(model.selection.isEmpty ? KeyboardShortcut("r", modifiers: .command) : nil)
        .help(isNested ? String(localized: "Rescan This Folder (⌘R)") : String(localized: "Rescan (⌘R)"))
    }
}

/// Demo `.path`: volume and parent folders in the secondary color, then the browsed trail; the last
/// crumb is semibold. Every trail crumb jumps back to that level; ⌘↑ goes up one.
struct DiskUsagePath: View {
    let scanRoot: URL
    let trail: [DiskUsageNode]
    let onSelect: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(Array(Self.prefix(for: scanRoot).enumerated()), id: \.offset) { _, name in
                    Text(name).foregroundStyle(Theme.Palette.textSecondary)
                    chevron
                }
                ForEach(Array(trail.enumerated()), id: \.element.id) { index, node in
                    if index > 0 { chevron }
                    crumb(node, index: index)
                }
            }
            .font(.system(size: 13))
            .lineLimit(1)
        }
        .scrollIndicators(.never)
        .defaultScrollAnchor(.trailing)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            Button("Up One Level") { if trail.count > 1 { onSelect(trail.count - 2) } }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Theme.Palette.textTertiary)
    }

    private func crumb(_ node: DiskUsageNode, index: Int) -> some View {
        let isLast = index == trail.count - 1
        return Button(DiskUsageStyle.folderTitle(node, isScanRoot: index == 0)) { onSelect(index) }
            .buttonStyle(.plain)
            .fontWeight(isLast ? .semibold : .regular)
            .foregroundStyle(isLast ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
    }

    /// "Macintosh HD", "Users" for /Users/name: the volume, then the scan root's parent folder
    /// ("…" stands in for anything between).
    static func prefix(for root: URL) -> [String] {
        let volumeURL = (try? root.resourceValues(forKeys: [.volumeURLKey]).volume) ?? URL(fileURLWithPath: "/")
        let volumeName = (try? volumeURL.resourceValues(forKeys: [.volumeNameKey]).volumeName)
            ?? (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeNameKey]).volumeName)
            ?? "/"
        let volumeDepth = volumeURL.standardizedFileURL.pathComponents.count
        let parents = Array(root.standardizedFileURL.pathComponents.dropLast().dropFirst(volumeDepth))
        guard let parent = parents.last else { return [volumeName] }
        return parents.count > 1 ? [volumeName, "…", parent] : [volumeName, parent]
    }
}
