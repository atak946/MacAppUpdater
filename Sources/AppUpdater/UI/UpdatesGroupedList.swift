import AppUpdaterCore
import SwiftUI

/// Updates page body: security fixes as callouts on top, then "Ready to install", "Needs you"
/// and "Updated" sections (demo `.section`), each with its check-all box, count and total size.
struct UpdatesGroupedList: View {
    let viewModel: UpdatesViewModel
    let updates: [AvailableUpdate]
    @Binding var selection: Set<AvailableUpdate.ID>
    /// Row whose release-notes preview is showing (demo `.pop`); space toggles it for the focused row.
    @Binding var previewID: AvailableUpdate.ID?
    /// Row shown in the inspector.
    var focusedID: AvailableUpdate.ID?
    var onFocus: (AvailableUpdate) -> Void = { _ in }

    @State private var hoveredID: AvailableUpdate.ID?
    @State private var isPreviewHovered = false
    @State private var previewTask: Task<Void, Never>?

    enum Group: CaseIterable {
        case ready, needsYou, done

        var title: String {
            switch self {
            case .ready: String(localized: "Ready to install")
            case .needsYou: String(localized: "Needs you")
            case .done: String(localized: "Updated")
            }
        }
    }

    /// Rows in the order they appear on screen (security callouts, then each group), for ↑↓.
    static func displayOrder(_ updates: [AvailableUpdate], viewModel: UpdatesViewModel) -> [AvailableUpdate] {
        let security = securityCallouts(updates, viewModel: viewModel)
        let ids = Set(security.map(\.id))
        return security + Group.allCases.flatMap { members(of: $0, in: updates, excluding: ids, viewModel: viewModel) }
    }

    static func securityCallouts(_ updates: [AvailableUpdate], viewModel: UpdatesViewModel) -> [AvailableUpdate] {
        updates.filter { $0.securityInfo != nil && viewModel.installState(for: $0) != .installed }
    }

    static func members(
        of group: Group, in updates: [AvailableUpdate], excluding security: Set<AvailableUpdate.ID>,
        viewModel: UpdatesViewModel
    ) -> [AvailableUpdate] {
        let installable = Set(viewModel.installableUpdates.map(\.id))
        return updates.filter { update in
            guard !security.contains(update.id) else { return false }
            let state = viewModel.installState(for: update)
            let isReady = installable.contains(update.id) || state.isBusy
            switch group {
            case .done: return state == .installed
            case .ready: return state != .installed && isReady
            case .needsYou: return state != .installed && !isReady
            }
        }
    }

    var body: some View {
        let security = Self.securityCallouts(updates, viewModel: viewModel)
        let securityIDs = Set(security.map(\.id))
        VStack(alignment: .leading, spacing: 0) {
            ForEach(security) { update in
                UpdatesSecurityCallout(
                    update: update, viewModel: viewModel, selection: $selection, isFocused: focusedID == update.id
                )
                .onTapGesture { onFocus(update) }
                .anchorPreference(key: ReleaseNotesPreviewAnchorKey.self, value: .bounds) { previewID == update.id ? $0 : nil }
                .id(update.id)
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
            }
            ForEach(Group.allCases, id: \.self) { group in
                let members = Self.members(of: group, in: updates, excluding: securityIDs, viewModel: viewModel)
                if !members.isEmpty {
                    section(group, members)
                        .padding(.top, 18)
                        .padding(.horizontal, 20)
                }
            }
        }
        .overlayPreferenceValue(ReleaseNotesPreviewAnchorKey.self) { anchor in
            GeometryReader { proxy in
                if let anchor, let update = updates.first(where: { $0.id == previewID }) {
                    let row = proxy[anchor]
                    ReleaseNotesPreview(
                        update: update,
                        releaseDate: viewModel.releaseDateLabel(for: update),
                        loader: viewModel.releaseNotesLoader
                    )
                    .onHover(perform: previewHovered)
                    .offset(
                        x: min(row.minX + Self.previewOffset, proxy.size.width - ReleaseNotesPreview.width),
                        y: row.maxY + 6
                    )
                    .transition(.opacity.combined(with: .offset(y: -4)))
                }
            }
        }
        .animation(.easeOut(duration: 0.15), value: previewID)
    }

    // MARK: Section

    private func section(_ group: Group, _ members: [AvailableUpdate]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            UpdatesSectionHeader(
                title: group.title,
                count: members.count,
                meta: viewModel.totalDownloadSize(members),
                selection: group == .done ? nil : selectionState(members),
                onToggleAll: { toggleAll(members) }
            )
            ForEach(Array(members.enumerated()), id: \.element.id) { index, update in
                row(update, showsSeparator: index > 0 && !isHighlighted(members[index - 1]) && !isHighlighted(update))
            }
        }
    }

    private func isHighlighted(_ update: AvailableUpdate) -> Bool {
        hoveredID == update.id || selection.contains(update.id) || focusedID == update.id
    }

    private func row(_ update: AvailableUpdate, showsSeparator: Bool) -> some View {
        let isSelected = selection.contains(update.id)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: UpdatesTableMetrics.gap) {
            if UpdatesListView.isSelectable(viewModel.installState(for: update)) {
                CleanupCheckbox(state: isSelected ? .all : .none) { toggle(update) }
                    .help(String(localized: "Select \(update.app.name)"))
            } else {
                Color.clear.frame(width: UpdatesTableMetrics.checkbox, height: UpdatesTableMetrics.checkbox)
            }
            UpdateRowView(update: update, viewModel: viewModel).tableStyle()
        }
        .padding(.leading, UpdatesTableMetrics.leadingInset)
        .padding(.trailing, UpdatesTableMetrics.trailingInset)
        .background(shape.fill(isSelected ? Theme.Palette.selectionFill : (hoveredID == update.id ? Theme.Palette.hoverFill : .clear)))
        .overlay(shape.strokeBorder(Theme.Palette.focusRing, lineWidth: focusedID == update.id ? 1.5 : 0))
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5)
                    .padding(.leading, UpdatesTableMetrics.separatorInset)
                    .padding(.trailing, UpdatesTableMetrics.trailingInset)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onFocus(update) }
        .onHover { rowHovered(update, $0) }
        .anchorPreference(key: ReleaseNotesPreviewAnchorKey.self, value: .bounds) { previewID == update.id ? $0 : nil }
        .id(update.id)
    }

    // MARK: Release-notes preview

    /// Demo `showPop`: the card starts 300 pt in from the row's leading edge, 6 pt below it.
    private static let previewOffset: CGFloat = 300
    private static let previewDelay: Duration = .milliseconds(450)
    private static let previewGrace: Duration = .milliseconds(150)

    /// Hovering a row with notes for 450 ms shows its preview; leaving it (and the card) hides it.
    private func rowHovered(_ update: AvailableUpdate, _ isInside: Bool) {
        if isInside {
            hoveredID = update.id
        } else if hoveredID == update.id {
            hoveredID = nil
        }
        previewTask?.cancel()
        if isInside {
            if previewID != nil, previewID != update.id { previewID = nil }
            guard update.releaseNotes != nil, previewID != update.id else { return }
            previewTask = Task {
                try? await Task.sleep(for: Self.previewDelay)
                guard !Task.isCancelled else { return }
                previewID = update.id
            }
        } else {
            scheduleHide()
        }
    }

    private func previewHovered(_ isInside: Bool) {
        isPreviewHovered = isInside
        if isInside {
            previewTask?.cancel()
        } else {
            scheduleHide()
        }
    }

    private func scheduleHide() {
        previewTask?.cancel()
        previewTask = Task {
            try? await Task.sleep(for: Self.previewGrace)
            guard !Task.isCancelled, !isPreviewHovered else { return }
            previewID = nil
        }
    }

    // MARK: Selection

    private func toggle(_ update: AvailableUpdate) {
        selection = selection.contains(update.id) ? selection.subtracting([update.id]) : selection.union([update.id])
    }

    private func selectableIDs(_ list: [AvailableUpdate]) -> Set<AvailableUpdate.ID> {
        Set(list.filter { UpdatesListView.isSelectable(viewModel.installState(for: $0)) }.map(\.id))
    }

    private func toggleAll(_ list: [AvailableUpdate]) {
        let ids = selectableIDs(list)
        selection = ids.isSubset(of: selection) ? selection.subtracting(ids) : selection.union(ids)
    }

    private func selectionState(_ list: [AvailableUpdate]) -> CleanupModel.GroupSelection {
        let ids = selectableIDs(list)
        let checked = ids.intersection(selection).count
        if checked == 0 || ids.isEmpty { return .none }
        return checked == ids.count ? .all : .some
    }
}

/// Demo `.sec-h`: check-all box, 13 pt title, quiet count, optional mono hint and chevron, size on the right.
struct UpdatesSectionHeader<Accessory: View>: View {
    let title: String
    let count: Int
    var meta: String?
    /// Nil hides the check-all box (the "Updated" group).
    var selection: CleanupModel.GroupSelection?
    var onToggleAll: () -> Void = {}
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 10) {
            if let selection {
                CleanupCheckbox(state: selection, action: onToggleAll)
                    .help(String(localized: "Select all in \(title)"))
            }
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Text(verbatim: "\(count)").font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.Palette.textTertiary)
            accessory
            Spacer(minLength: 0)
            if let meta {
                Text(meta).font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .padding(.leading, UpdatesTableMetrics.leadingInset)
        .padding(.trailing, UpdatesTableMetrics.trailingInset)
        .frame(height: 30)
    }
}

extension UpdatesSectionHeader where Accessory == EmptyView {
    init(
        title: String, count: Int, meta: String?, selection: CleanupModel.GroupSelection?,
        onToggleAll: @escaping () -> Void
    ) {
        self.init(title: title, count: count, meta: meta, selection: selection, onToggleAll: onToggleAll) { EmptyView() }
    }
}

/// Bounds of the row whose release-notes preview is showing.
private struct ReleaseNotesPreviewAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}
