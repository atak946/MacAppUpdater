import MaintenanceCore
import SwiftUI

/// Demo `.sheet` + `.scrim`: a confirmation that drops from the toolbar, listing what goes where.
struct CleanupConfirmSheet: View {
    let model: CleanupModel
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.16)
                .overlay(Color.black.opacity(0.26).opacity(isDark ? 1 : 0))
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)
            sheet
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    private var isDark: Bool { colorScheme == .dark }

    private var selected: [CleanupItem] { model.selectedItems }
    private var permanent: [CleanupItem] { selected.filter { $0.category.isPermanent } }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                DemoGlyph(symbol: "trash", size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Move \(selected.count) items to the Trash?")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.top, 1)
                    message
                        .font(.system(size: 12.5))
                        .lineSpacing(2)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            summaryList.padding(.top, 14)
            HStack(spacing: 8) {
                Text("Review-first categories stay untouched unless you select them.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textTertiary)
                Spacer(minLength: 0)
                Button("Cancel", action: onCancel).buttonStyle(.secondary).keyboardShortcut(.cancelAction)
                Button("Move to Trash", action: onConfirm).buttonStyle(.primary).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
        .padding(EdgeInsets(top: 20, leading: 20, bottom: 16, trailing: 20))
        .frame(width: 460)
        .background(
            UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
                .fill(Theme.Palette.canvas)
                .shadow(color: Theme.Palette.floatingShadow, radius: 18, y: 12)
        )
        .overlay(
            UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
                .strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5)
        )
    }

    private var message: Text {
        let base = Text("This frees ")
            + Text(CleanupFormat.bytes(model.selectedSize)).foregroundStyle(Theme.Palette.textPrimary).fontWeight(.semibold)
            + Text(". Items go to the Trash, so you can restore them until you empty it.")
        guard !permanent.isEmpty else { return base }
        return base + Text(verbatim: " ")
            + Text("\(permanent.count) items already in the Trash are deleted permanently.")
                .foregroundStyle(Theme.Palette.danger).fontWeight(.semibold)
    }

    private var summaryList: some View {
        let groups = CleanupCategory.displayOrder.compactMap { category -> (CleanupCategory, [CleanupItem])? in
            let items = selected.filter { $0.category == category }
            return items.isEmpty ? nil : (category, items)
        }
        return VStack(spacing: 0) {
            ForEach(groups, id: \.0) { category, items in
                line(
                    glyph: CleanupGlyph(category: category, size: 24, tint: category.isPermanent ? Theme.Palette.danger : Theme.Palette.textSecondary),
                    title: category.title,
                    count: category.isPermanent
                        ? String(localized: "deleted permanently · \(items.count) items")
                        : String(localized: "\(items.count) items"),
                    size: items.reduce(0) { $0 + $1.sizeInBytes },
                    tint: category.isPermanent ? Theme.Palette.danger : nil
                )
            }
            Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.top, 4)
            line(glyph: Color.clear.frame(width: 24, height: 24), title: String(localized: "Total"),
                 count: String(localized: "\(selected.count) items"), size: model.selectedSize, tint: nil, isTotal: true)
        }
        .padding(.vertical, 4)
        .demoCard()
    }

    private func line(glyph: some View, title: String, count: String, size: Int64, tint: Color?, isTotal: Bool = false) -> some View {
        HStack(spacing: 10) {
            glyph
            Text(title).foregroundStyle(tint ?? Theme.Palette.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
            Text(count).font(.system(size: 11.5)).foregroundStyle(tint?.opacity(0.8) ?? Theme.Palette.textTertiary)
                .lineLimit(1).fixedSize()
            Text(CleanupFormat.bytes(size)).monospacedDigit()
                .foregroundStyle(isTotal ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .frame(width: 64, alignment: .trailing)
        }
        .font(.system(size: 12.5, weight: isTotal ? .semibold : .regular))
        .padding(.horizontal, 12)
        .frame(height: isTotal ? 36 : 34)
    }
}
