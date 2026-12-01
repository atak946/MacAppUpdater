import SwiftUI

/// `.empty`: nothing in the list matches the search or filters.
struct ApplicationsNoMatchView: View {
    let query: String
    let onClear: () -> Void

    var body: some View {
        ApplicationsEmptyView(
            symbol: "line.3.horizontal.decrease",
            title: String(localized: "No apps match"),
            message: query.isEmpty
                ? String(localized: "Nothing matches these filters. Try another filter or search term.")
                : String(localized: "Nothing matches “\(query)”. Try another filter or search term.")
        ) {
            Button("Clear Search and Filters", action: onClear)
                .buttonStyle(.secondary)
                .controlSize(.small)
                .padding(.top, 12)
        }
    }
}

/// `.empty` layout: 44 pt glyph tile, title, message and an optional button, 72 pt from the top.
struct ApplicationsEmptyView<Action: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var action: Action

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 19))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.Palette.sunken))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
                .padding(.bottom, 8)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .fixedSize(horizontal: false, vertical: true)
            action
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 72)
    }
}

extension ApplicationsEmptyView where Action == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

/// `.insp-empty`: nothing selected.
struct ApplicationsInspectorPlaceholder: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("No Selection").fontWeight(.medium).foregroundStyle(Theme.Palette.textSecondary)
            Text("Select an app to see its details.").foregroundStyle(Theme.Palette.textTertiary)
        }
        .font(.system(size: 13))
        .multilineTextAlignment(.center)
        .frame(width: AppInspector.width)
        .frame(maxHeight: .infinity)
        .background(Theme.Palette.surface)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
    }
}
