import MaintenanceCore
import SwiftUI

/// `.card.tcard`: column header, then skeleton rows while reading, the "no match" message, or the jobs
/// with Apple's own under a "Part of macOS" divider.
struct StartupTable: View {
    let model: StartupModel
    let content: StartupPageContent
    let selectedID: StartupItem.ID?
    let onSelect: (StartupItem) -> Void
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            StartupColumnHeader(sort: content.sort)
            if model.isReading {
                ForEach(0..<7, id: \.self) { StartupSkeletonRow(index: $0) }
            } else if content.visible.isEmpty {
                emptyState
            } else {
                rows(content.ownItems)
                if !content.appleItems.isEmpty {
                    appleDivider
                    rows(content.appleItems)
                }
            }
        }
        .demoCard()
        .padding(.horizontal, 20)
    }

    private func rows(_ items: [StartupItem]) -> some View {
        let firstID = items.first?.id
        return ForEach(items) { item in
            StartupItemRow(
                item: item,
                icon: model.icon(for: item),
                isPending: model.isPending(item),
                isSelected: item.id == selectedID,
                showsSeparator: item.id != firstID,
                onSelect: { onSelect(item) },
                onToggle: { enabled in Task { await model.setEnabled(enabled, for: item) } },
                onReveal: { model.revealInFinder(item) }
            )
            .id(item.id)
            .contextMenu { StartupItemMenu(model: model, item: item) }
        }
    }

    /// `.apple-div`.
    private var appleDivider: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal").font(.system(size: 11, weight: .medium))
            Text("Part of macOS · read-only")
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(Theme.Palette.textTertiary)
        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
        .padding(.leading, StartupListMetrics.dividerInset)
        .background(Theme.Palette.sunken)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    /// `.t-empty`.
    private var emptyState: some View {
        VStack(spacing: 6) {
            DemoGlyph(symbol: "line.3.horizontal.decrease", size: 40).padding(.bottom, 4)
            Text(emptyTitle)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            Text("Try another filter or search term.")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
            Button("Clear Search and Filter", action: onClear)
                .buttonStyle(.secondary)
                .controlSize(.small)
                .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 44, leading: 16, bottom: 48, trailing: 16))
    }

    private var emptyTitle: String {
        let query = content.search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty
            ? String(localized: "No startup items match")
            : String(localized: "No startup items match “\(query)”")
    }
}

/// `.skel`: a breathing placeholder row in the table's grid.
private struct StartupSkeletonRow: View {
    let index: Int
    @State private var isDimmed = false

    var body: some View {
        HStack(spacing: StartupListMetrics.gap) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken)
                .frame(width: StartupListMetrics.icon, height: StartupListMetrics.icon)
            GeometryReader { proxy in
                VStack(alignment: .leading, spacing: 7) {
                    bar(height: 10).frame(width: proxy.size.width * fraction(30, 17, 30))
                    bar(height: 9).frame(width: proxy.size.width * fraction(50, 23, 35))
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: StartupListMetrics.reveal, height: 1)
            bar(height: 9).frame(width: StartupListMetrics.kind * 0.7).frame(width: StartupListMetrics.kind, alignment: .leading)
            bar(height: 9).frame(width: StartupListMetrics.signer * 0.6).frame(width: StartupListMetrics.signer, alignment: .leading)
            Capsule().fill(Theme.Palette.sunken).frame(width: 26, height: 15)
                .frame(width: StartupListMetrics.toggle, alignment: .trailing)
        }
        .padding(.horizontal, StartupListMetrics.rowHorizontal)
        .frame(height: StartupListMetrics.rowHeight)
        .opacity(isDimmed ? 0.55 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever().delay(Double(index) * 0.08)) { isDimmed = true }
        }
        .accessibilityHidden(true)
    }

    private func bar(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.sunken).frame(height: height)
    }

    /// Mirrors the demo's `30 + (k * 17) % 30` style widths.
    private func fraction(_ base: Int, _ step: Int, _ range: Int) -> CGFloat {
        CGFloat(base + (index * step) % range) / 100
    }
}

/// Right-click menu of a job row.
struct StartupItemMenu: View {
    let model: StartupModel
    let item: StartupItem

    var body: some View {
        if item.isControllable {
            Button(
                item.isEnabled ? String(localized: "Disable at Login") : String(localized: "Enable at Login"),
                systemImage: item.requiresAdmin ? "lock.open" : "power") {
                Task { await model.setEnabled(!item.isEnabled, for: item) }
            }
            Divider()
        }
        Button("Reveal Plist in Finder", systemImage: "doc") { model.revealInFinder(item) }
        if item.executableURL != nil, !item.isMissingExecutable {
            Button("Reveal Executable in Finder", systemImage: "terminal") { model.revealExecutable(item) }
        }
        Button("Copy Label", systemImage: "doc.on.doc") { model.copyLabel(item) }
    }
}
