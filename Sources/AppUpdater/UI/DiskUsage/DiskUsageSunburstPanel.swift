import MaintenanceCore
import SwiftUI

/// Demo `.chart-col`: the 300 pt sunburst over an "Inside <folder>" list of the four biggest items
/// in the hovered (or checked, or largest) child, then "Changes since <date>" for the last scan.
struct DiskUsageSunburstPanel: View {
    let folder: DiskUsageNode
    /// "Home" for the home folder, else the folder's name.
    let title: String
    @Binding var hoveredID: String?
    let selection: Set<String>
    let onOpen: ([DiskUsageNode]) -> Void
    var changes: DiskUsageModel.Changes = .pending
    var onShowChange: (String) -> Void = { _ in }

    private static let insideCount = 4

    var body: some View {
        let layout = DiskUsageSunburstLayout(folder: folder)
        VStack(alignment: .leading, spacing: 0) {
            DiskUsageSunburst(
                folder: folder, title: title, layout: layout, hoveredID: $hoveredID, selection: selection, onOpen: onOpen
            )
            .frame(maxWidth: .infinity)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    if let focus = focus(layout) {
                        inside(focus).padding(.top, 18)
                    }
                    DiskUsageChangesPanel(changes: changes, onShow: onShowChange)
                        .padding(.top, 20)
                }
            }
            .scrollIndicators(.automatic)
        }
        .padding(EdgeInsets(top: 18, leading: 28, bottom: 20, trailing: 24))
        .frame(width: DiskUsageStyle.chartColumnWidth)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Hovered child (or the child under a hovered outer segment), else the first checked folder,
    /// else the largest folder.
    private func focus(_ layout: DiskUsageSunburstLayout) -> DiskUsageNode? {
        if let hovered = layout.segment(id: hoveredID) {
            if hovered.ring == 0 { return hovered.node }
            return layout.segment(id: hovered.parentID)?.node
        }
        if let checked = folder.children.first(where: { selection.contains($0.id) && $0.isFolder }) {
            return checked
        }
        return folder.children.first { DiskUsageStyle.canOpen($0) }
    }

    /// `.inside`: h4 with the size on the right, then name · size over a 3 pt bar per item.
    private func inside(_ focus: DiskUsageNode) -> some View {
        let name = DiskUsageStyle.displayName(focus)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(focus.children.isEmpty ? name : String(localized: "Inside \(name)"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                Text(DiskUsageStyle.bytes(focus.sizeInBytes))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            if !focus.children.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(focus.children.prefix(Self.insideCount)) { child in
                        insideRow(child, parentSize: focus.sizeInBytes)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func insideRow(_ child: DiskUsageNode, parentSize: Int64) -> some View {
        let share = Double(child.sizeInBytes) / Double(max(parentSize, 1))
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Text(DiskUsageStyle.displayName(child))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                Text(DiskUsageStyle.bytes(child.sizeInBytes))
                    .monospacedDigit()
                    .foregroundStyle(Theme.Palette.textPrimary)
            }
            .font(.system(size: 12))
            DiskUsageMeter(share: share, height: 3)
        }
    }
}

/// `.share i` / `.inside li i`: flat share bar on a hairline track.
struct DiskUsageMeter: View {
    let share: Double
    var tint: Color = Theme.Palette.textTertiary
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(Theme.Palette.hairline)
                RoundedRectangle(cornerRadius: 2)
                    .fill(tint)
                    .frame(width: proxy.size.width * min(1, max(0, share)))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
