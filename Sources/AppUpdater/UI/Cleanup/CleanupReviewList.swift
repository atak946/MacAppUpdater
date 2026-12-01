import MaintenanceCore
import SwiftUI

/// Review state: summary, the "Selected to remove" card, the permanent-deletion note and both sections.
struct CleanupReviewList: View {
    let model: CleanupModel
    let page: CleanupPageContent
    let focused: CleanupCategory?
    @Binding var expanded: Set<CleanupCategory>
    @Binding var showsAll: Set<CleanupCategory>
    let onFocus: (CleanupCategory) -> Void
    let onClean: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoPageHead(title: String(localized: "Cleanup"), summary: summary)
            CleanupReclaimCard(model: model, report: page.report, onClean: onClean)
            if !trashSelection.isEmpty { trashNote }
            ForEach(CleanupSectionKind.allCases, id: \.self) { kind in
                let groups = page.groups(in: kind)
                if !groups.isEmpty { section(kind, groups: groups) }
            }
            scannedFooter
        }
    }

    private var trashSelection: [CleanupItem] { model.selectedItems.filter { $0.category.isPermanent } }

    private var summary: Text {
        let report = page.report
        let found = Text("\(CleanupFormat.bytes(report.totalSize)) found in \(report.groups.count) categories. ")
        let selected = model.selectedItems
        guard !selected.isEmpty else { return found + Text("Nothing selected yet.") }
        let allSafe = selected.allSatisfy { $0.category.isSelectedByDefault }
        return found
            + Text("\(CleanupFormat.bytes(model.selectedSize)) selected").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
            + Text(" across \(selected.count) items")
            + Text(allSafe ? LocalizedStringKey(" — all of it safe to remove.") : LocalizedStringKey("."))
    }

    private var trashNote: some View {
        let items = trashSelection
        let size = CleanupFormat.bytes(items.reduce(0) { $0 + $1.sizeInBytes })
        return CleanupNote(
            symbol: "trash.slash", tint: Theme.Palette.danger,
            title: items.count == 1
                ? String(localized: "1 item already in the Trash (\(size)) will be deleted permanently")
                : String(localized: "\(items.count) items already in the Trash (\(size)) will be deleted permanently"),
            message: String(localized: "Everything else goes to the Trash and can be put back until you empty it.")
        ) {
            Button("Keep Them") { model.deselect(items) }.buttonStyle(.secondary).controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    private func section(_ kind: CleanupSectionKind, groups: [CleanupGroup]) -> some View {
        let items = groups.flatMap(\.items)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                CleanupCheckbox(state: model.selectionState(of: items)) { model.toggleItems(items) }
                    .accessibilityLabel(Text("Select all"))
                CleanupSafetyLabel(kind: kind)
                Text("\(groups.count)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Palette.textTertiary)
                Text(kind.hint).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                Spacer(minLength: 0)
                Text(CleanupFormat.bytes(items.reduce(0) { $0 + $1.sizeInBytes }))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(height: 30)
            .padding(.bottom, 4)
            VStack(spacing: 0) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                    CleanupCategoryRow(
                        model: model, group: group, isFocused: focused == group.category,
                        isExpanded: expanded.contains(group.category),
                        showsAll: showsAll.contains(group.category),
                        onFocus: { onFocus(group.category) },
                        onToggleExpanded: { toggle(group.category) },
                        onShowAll: { showsAll.insert(group.category) }
                    )
                    .id(group.category)
                }
            }
            .demoCard()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private func toggle(_ category: CleanupCategory) {
        withAnimation(Theme.Motion.content) {
            if expanded.contains(category) { expanded.remove(category) } else { expanded.insert(category) }
        }
    }

    private var scannedFooter: some View {
        HStack(spacing: 14) {
            Text("\(page.report.groups.count) categories scanned · \(RelativeDay.relative(page.report.scannedAt))")
            HStack(spacing: 4) {
                Kbd(keys: "⌘R")
                Text("rescan")
            }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(Theme.Palette.textTertiary)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }
}

/// `.reclaim-card`: what will be removed, the effect on free space and a bar of every item.
private struct CleanupReclaimCard: View {
    let model: CleanupModel
    let report: CleanupScanReport
    let onClean: () -> Void

    @State private var volume = VolumeCapacity.startupVolume()

    private var selected: [CleanupItem] { model.selectedItems }
    private var permanentBytes: Int64 { selected.filter { $0.category.isPermanent }.reduce(0) { $0 + $1.sizeInBytes } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Selected to remove").font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(CleanupFormat.bytes(model.selectedSize))
                            .font(.system(size: 32, weight: .semibold))
                            .tracking(-0.8)
                            .foregroundStyle(Theme.Palette.textPrimary)
                        Text(countText).font(.system(size: 13)).foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 6) {
                    Button("Move to Trash…", action: onClean)
                        .buttonStyle(.primary)
                        .disabled(selected.isEmpty)
                        .help("Move selected items to the Trash")
                    effect
                }
            }
            CleanupItemBar(report: report, model: model)
                .frame(height: 10)
                .padding(.top, 14)
                .padding(.bottom, 10)
            HStack(spacing: 16) {
                key(Theme.Palette.brand, String(localized: "To the Trash \(CleanupFormat.bytes(model.selectedSize - permanentBytes))"))
                if permanentBytes > 0 {
                    key(Theme.Palette.danger, String(localized: "Deleted permanently \(CleanupFormat.bytes(permanentBytes))"))
                }
                key(Theme.Palette.track, String(localized: "Kept \(CleanupFormat.bytes(report.totalSize - model.selectedSize))"))
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.Palette.textSecondary)
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 14, trailing: 18))
        .demoCard()
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    private var countText: String {
        let categories = Set(selected.map(\.category)).count
        if selected.isEmpty { return String(localized: "Nothing selected") }
        return String(localized: "\(selected.count) items in \(categories) categories")
    }

    @ViewBuilder
    private var effect: some View {
        if let volume {
            let after = volume.availableBytes + model.selectedSize
            (Text(verbatim: "\(volume.name) ")
                + Text(CleanupFormat.bytes(volume.availableBytes)).foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                + Text(verbatim: "  →  ").foregroundStyle(Theme.Palette.textTertiary)
                + Text(CleanupFormat.bytes(after)).foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                + Text(" free"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
        }
    }

    private func key(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(title)
        }
        .fixedSize()
    }
}

/// `.rc-bar`: one segment per item, accent when selected, red when it is deleted permanently.
private struct CleanupItemBar: View {
    let report: CleanupScanReport
    let model: CleanupModel

    var body: some View {
        let items = CleanupCategory.displayOrder.flatMap { category in
            report.groups.first { $0.category == category }?.items ?? []
        }
        let total = max(Double(report.totalSize), 1)
        GeometryReader { proxy in
            let gaps = CGFloat(max(items.count - 1, 0)) * 1.5
            let width = max(proxy.size.width - gaps, 0)
            HStack(spacing: 1.5) {
                ForEach(items) { item in
                    Rectangle()
                        .fill(color(item))
                        .frame(width: width * CGFloat(Double(item.sizeInBytes) / total))
                }
            }
        }
        .background(Theme.Palette.track)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }

    private func color(_ item: CleanupItem) -> Color {
        guard model.isSelected(item) else { return Theme.Palette.track }
        return item.category.isPermanent ? Theme.Palette.danger : Theme.Palette.brand
    }
}
