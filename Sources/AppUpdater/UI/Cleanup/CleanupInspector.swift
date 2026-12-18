import AppKit
import MaintenanceCore
import SwiftUI

/// Inspector for the focused category: selection, location, what removing it does and the largest items.
struct CleanupInspector: View {
    let model: CleanupModel
    let group: CleanupGroup

    private var category: CleanupCategory { group.category }

    var body: some View {
        let selected = group.items.filter(model.isSelected)
        InspectorLayout {
            InspectorHero(
                title: category.title,
                subtitle: String(localized: "\(group.items.count) items · \(CleanupFormat.bytes(group.totalSize))")
            ) {
                CleanupGlyph(category: category, size: 56)
            } badge: {
                badge
            }
            InspectorFacts(rows: [
                .init(label: String(localized: "Selected"), value: String(localized: "\(selected.count) of \(group.items.count) · \(CleanupFormat.bytes(selected.reduce(0) { $0 + $1.sizeInBytes }))")),
                .init(label: String(localized: "Preselected"), value: category.isSelectedByDefault ? String(localized: "Yes") : String(localized: "No")),
                .init(label: String(localized: "Location"), value: category.location, isBlock: true),
            ])
            InspectorListHeader(title: String(localized: "When you remove it"))
            effects
            HStack {
                Text("Largest items").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(CleanupFormat.bytes(group.totalSize)).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
            }
            .padding(.top, 12)
            .padding(.bottom, 8)
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
            largestItems
        } footer: {
            InspectorButtonRow {
                Button { model.toggleGroup(group) } label: {
                    Text(model.selectionState(of: group) == .all ? "Deselect All" : "Select All").fixedSize().frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                if group.items.contains(where: \.url.isFileURL) {
                    Button { revealLocation() } label: { Text("Show in Finder").fixedSize().frame(maxWidth: .infinity) }
                        .buttonStyle(.secondary)
                }
            }
            InspectorHints(hints: [
                (["↑", "↓"], String(localized: "move")), (["space"], String(localized: "select")), (["→"], String(localized: "expand")),
            ])
        }
    }

    @ViewBuilder
    private var badge: some View {
        if category.isPermanent {
            DemoBadge(title: String(localized: "Deleted permanently"), symbol: "trash.slash", tint: Theme.Palette.danger)
        } else if category.isSelectedByDefault {
            DemoBadge(title: String(localized: "Safe to remove"), symbol: "checkmark.circle", tint: Theme.Palette.success)
        } else {
            DemoBadge(title: String(localized: "Review first"), symbol: "exclamationmark.triangle", tint: Theme.Palette.warning)
        }
    }

    private var effects: some View {
        VStack(alignment: .leading, spacing: 10) {
            if category.isPermanent {
                effect("trash.slash", Theme.Palette.danger, String(localized: "Can't be undone"), String(localized: "These items skip the Trash."))
            } else {
                effect("arrow.counterclockwise", Theme.Palette.textTertiary, String(localized: "Goes to the Trash"),
                       String(localized: "Put items back from the Trash until you empty it."))
            }
            effect("arrow.clockwise", Theme.Palette.textTertiary, String(localized: "Afterwards"), category.afterRemoval)
            if let reason = category.reviewReason {
                effect("exclamationmark.triangle", Theme.Palette.warning, String(localized: "Why review"), reason)
            }
        }
        .padding(.bottom, 6)
    }

    private func effect(_ symbol: String, _ tint: Color, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(tint).frame(width: 16).padding(.top, 2)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                Text(text).font(.system(size: 12.5)).lineSpacing(2).foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var largestItems: some View {
        let top = group.items.sorted { $0.sizeInBytes > $1.sizeInBytes }.prefix(4)
        let largest = Double(max(top.first?.sizeInBytes ?? 1, 1))
        return VStack(spacing: 7) {
            ForEach(Array(top)) { item in
                VStack(spacing: 3) {
                    HStack {
                        Text(item.displayName).foregroundStyle(Theme.Palette.textSecondary).lineLimit(1)
                        Spacer(minLength: 10)
                        Text(CleanupFormat.bytes(item.sizeInBytes)).monospacedDigit()
                    }
                    .font(.system(size: 12))
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.Palette.hairline)
                            Capsule()
                                .fill(model.isSelected(item) ? Theme.Palette.brand : Theme.Palette.textTertiary)
                                .frame(width: proxy.size.width * CGFloat(Double(item.sizeInBytes) / largest))
                        }
                    }
                    .frame(height: 3)
                }
                .contentShape(Rectangle())
                .contextMenu {
                    if item.url.isFileURL {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                        Divider()
                    }
                    Button("Don't Suggest Again") {
                        withAnimation(Theme.Motion.content) { model.excludeFromSuggestions(item) }
                    }
                }
            }
        }
    }

    private func revealLocation() {
        let urls = group.items.lazy.map(\.url).filter(\.isFileURL).prefix(1)
        NSWorkspace.shared.activateFileViewerSelecting(Array(urls))
    }
}
