import SwiftUI

/// Segmented control shared by list pages; the selected segment is a raised neutral chip that slides between options.
struct FilterCapsule<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    /// Badge count per option; nil hides the badges.
    var count: ((Option) -> Int)?

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.s + 1, style: .continuous).fill(Theme.Palette.sunken))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Filter"))
    }

    private func segment(_ option: Option) -> some View {
        let isSelected = selection == option
        return Button {
            withAnimation(Theme.Motion.content) { selection = option }
        } label: {
            HStack(spacing: 6) {
                Text(title(option))
                if let count {
                    Text("\(count(option))")
                    .font(.system(size: 11, weight: .regular).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .contentTransition(.numericText())
                }
            }
            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous)
                        .fill(Theme.Palette.control)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                        .matchedGeometryEffect(id: "selection", in: namespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}


/// The row between a page header and its list: the page's filters on the left and the page's
/// own search field on the right, so it is clear what the field searches.
struct PageToolbar<Filters: View>: View {
    /// Already localized, names what this page's search looks through.
    let prompt: String
    @Binding var search: String
    /// "N shown" while the search narrows the list; nil hides it.
    var shownCount: Int?
    @ViewBuilder var filters: Filters

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            filters
            Spacer(minLength: Theme.Spacing.l)
            if let shownCount, !SearchQuery(search).isEmpty {
                Text("\(shownCount) shown")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .contentTransition(.numericText())
            }
            GlassSearchField(prompt: prompt, text: $search)
        }
    }
}

extension PageToolbar where Filters == EmptyView {
    init(prompt: String, search: Binding<String>, shownCount: Int? = nil) {
        self.init(prompt: prompt, search: search, shownCount: shownCount) { EmptyView() }
    }
}
