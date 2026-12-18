import AppKit
import MaintenanceCore
import SwiftUI

/// `.cg`: one category row (`.crow`) and, when open, its items (`.irow`), grouped by app for leftovers.
struct CleanupCategoryRow: View {
    let model: CleanupModel
    let group: CleanupGroup
    let isFocused: Bool
    let isExpanded: Bool
    let showsAll: Bool
    let onFocus: () -> Void
    let onToggleExpanded: () -> Void
    let onShowAll: () -> Void

    @State private var isHovered = false

    /// Items shown before "Show all N" (unless only one more would be hidden).
    private static let limit = 5

    var body: some View {
        VStack(spacing: 0) {
            header
            if isExpanded {
                items.padding(.bottom, 8)
            }
        }
    }

    private var header: some View {
        let selected = group.items.filter(model.isSelected)
        return HStack(spacing: 12) {
            CleanupCheckbox(state: model.selectionState(of: group)) { model.toggleGroup(group) }
                .accessibilityLabel(Text("Select all \(group.category.title)"))
            CleanupGlyph(category: group.category)
            VStack(alignment: .leading, spacing: 1) {
                Text(group.category.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.Palette.textPrimary)
                Text(group.category.summary).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(selected.isEmpty
                ? String(localized: "\(group.items.count) items")
                : String(localized: "\(selected.count) of \(group.items.count) selected"))
                .font(.system(size: 12))
                .foregroundStyle(selected.isEmpty ? Theme.Palette.textTertiary : Theme.Palette.textSecondary)
                .lineLimit(1)
                .frame(width: 96, alignment: .trailing)
            Text(CleanupFormat.bytes(group.totalSize))
                .font(.system(size: 12.5, weight: selected.isEmpty ? .regular : .medium).monospacedDigit())
                .foregroundStyle(selected.isEmpty ? Theme.Palette.textSecondary : Theme.Palette.textPrimary)
                .frame(width: 68, alignment: .trailing)
            Button(action: onToggleExpanded) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(minHeight: 54)
        .background(isFocused ? Theme.Palette.selectionFill : isHovered ? Theme.Palette.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onFocus)
    }

    @ViewBuilder
    private var items: some View {
        if group.category == .removedAppLeftovers {
            ForEach(CleanupOwnerSection.sections(of: group.items)) { section in
                CleanupOwnerRow(model: model, section: section)
                ForEach(section.items) { item in
                    CleanupItemLine(model: model, item: item, leading: 86, showsSeparator: item != section.items.first)
                }
            }
        } else {
            let isTruncated = !showsAll && group.items.count > Self.limit + 1
            let shown = isTruncated ? Array(group.items.prefix(Self.limit)) : group.items
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                CleanupItemLine(model: model, item: item, leading: 60, showsSeparator: index > 0)
            }
            if isTruncated {
                Button(action: onShowAll) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        Text("Show all \(group.items.count)")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.brand)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .padding(.leading, 88)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// `.irow`: checkbox, app icon or file glyph, name over its path, evidence, Finder button and size.
private struct CleanupItemLine: View {
    let model: CleanupModel
    let item: CleanupItem
    let leading: CGFloat
    let showsSeparator: Bool

    @State private var isHovered = false

    var body: some View {
        let isOn = model.isSelected(item)
        HStack(spacing: 10) {
            CleanupCheckbox(state: isOn ? .all : .none) { model.toggle(item) }
                .accessibilityLabel(Text("Select \(item.displayName)"))
            icon.frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.displayName)
                    .font(.system(size: 12.5))
                    .foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                Text(item.displayPath)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .truncationMode(.head)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(item.evidence)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textTertiary)
                .lineLimit(1)
                .frame(width: 128, alignment: .trailing)
            Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: {
                Image(systemName: "arrow.up.forward.square").font(.system(size: 13))
            }
            .buttonStyle(IconButtonStyle())
            .frame(width: 26)
            .help("Show in Finder")
            .opacity(isHovered && item.url.isFileURL ? 1 : 0)
            .disabled(!item.url.isFileURL)
            Text(CleanupFormat.bytes(item.sizeInBytes))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .frame(width: 68, alignment: .trailing)
            Color.clear.frame(width: 16, height: 1)
        }
        .padding(.leading, leading)
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(isHovered ? Theme.Palette.hoverFill : Color.clear)
        .overlay(alignment: .top) {
            if showsSeparator && !isHovered {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5)
                    .padding(.leading, leading + 56).padding(.trailing, 12)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { model.toggle(item) }
        .contextMenu { menu }
    }

    @ViewBuilder
    private var menu: some View {
        if item.url.isFileURL {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Divider()
        }
        Button("Don't Suggest Again") {
            withAnimation(Theme.Motion.content) { model.excludeFromSuggestions(item) }
        }
    }

    @ViewBuilder
    private var icon: some View {
        if let image = model.appIcon(for: item) {
            Image(nsImage: image).resizable().interpolation(.high)
        } else {
            Image(systemName: isFolder ? "folder" : "doc")
                .font(.system(size: 14, weight: .light))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
    }

    private var isFolder: Bool {
        item.url.pathExtension.isEmpty || item.url.hasDirectoryPath
    }
}

/// `.orow`: the leftovers of one removed app, with a select-all checkbox.
private struct CleanupOwnerRow: View {
    let model: CleanupModel
    let section: CleanupOwnerSection

    var body: some View {
        HStack(spacing: 10) {
            CleanupCheckbox(state: model.selectionState(of: section.items)) { model.toggleItems(section.items) }
                .accessibilityLabel(Text("Select all leftovers of \(section.bundleIdentifier)"))
            (Text(verbatim: section.bundleIdentifier).font(.system(size: 12, weight: .medium, design: .monospaced))
                + Text(verbatim: "   ")
                + Text("\(section.items.count) items").font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textTertiary))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(CleanupFormat.bytes(section.totalSize))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .frame(width: 68, alignment: .trailing)
            Color.clear.frame(width: 16, height: 1)
        }
        .padding(.leading, 60)
        .padding(.trailing, 12)
        .frame(height: 34)
        .padding(.top, 2)
    }
}
