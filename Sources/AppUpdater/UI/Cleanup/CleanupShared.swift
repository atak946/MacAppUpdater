import MaintenanceCore
import SwiftUI

/// Column metrics shared by the grouped tables (Cleanup, Updates, Disk Usage, Command Line Tools).
enum CleanupTableMetrics {
    static let rowInset: CGFloat = 16
    static let checkbox: CGFloat = 17
    static let glyph: CGFloat = 28
    static let selectedWidth: CGFloat = 110
    static let sizeWidth: CGFloat = 76
    static let chevron: CGFloat = 16
    /// Where titles start: dividers and expanded items line up with it.
    static let titleInset: CGFloat = rowInset + checkbox + Theme.Spacing.m + glyph + Theme.Spacing.m
}

/// The two halves of the review list.
enum CleanupSectionKind: CaseIterable {
    case safe, review

    var title: String {
        switch self {
        case .safe: String(localized: "Safe to remove")
        case .review: String(localized: "Review first")
        }
    }

    var hint: String {
        switch self {
        case .safe: String(localized: "Apps and tools rebuild these on demand")
        case .review: String(localized: "Not preselected — check before removing")
        }
    }

    var tint: Color { self == .safe ? Theme.Palette.success : Theme.Palette.warning }

    func contains(_ category: CleanupCategory) -> Bool {
        (self == .safe) == category.isSelectedByDefault
    }
}

/// `.safety`: coloured dot and label of a section.
struct CleanupSafetyLabel: View {
    let kind: CleanupSectionKind

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(kind.tint).frame(width: 7, height: 7)
            Text(kind.title)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(kind.tint)
        .fixedSize()
    }
}

/// Demo `.chk`: 15 pt checkbox with checked, mixed and empty states.
struct CleanupCheckbox: View {
    let state: CleanupModel.GroupSelection
    var tint: Color = Theme.Palette.brand
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        Button(action: action) {
            ZStack {
                if state == .none {
                    shape.fill(Theme.Palette.control)
                        .overlay(shape.strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.08), radius: 0.5, y: 0.5)
                } else {
                    shape.fill(tint)
                    Image(systemName: state == .all ? "checkmark" : "minus")
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundStyle(Theme.Palette.onAccent)
                }
            }
            .frame(width: 15, height: 15)
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(accessibilityValue))
    }

    private var accessibilityValue: String {
        switch state {
        case .all: String(localized: "Selected")
        case .some: String(localized: "Partially selected")
        case .none: String(localized: "Not selected")
        }
    }
}

/// `.note`: tinted one-line callout with an action.
struct CleanupNote<Action: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    let message: String
    @ViewBuilder var action: Action

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(tint).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
                Text(message).font(.system(size: 12.5)).foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 12))
        .background(shape.fill(tint.opacity(tint == Theme.Palette.danger ? 0.05 : 0.07)))
        .overlay(shape.strokeBorder(tint.opacity(0.22), lineWidth: 0.5))
    }
}
