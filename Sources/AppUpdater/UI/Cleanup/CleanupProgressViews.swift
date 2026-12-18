import MaintenanceCore
import SwiftUI

/// Start state: what a scan looks at, split by safety, with the Full Disk Access note.
struct CleanupStartView: View {
    let model: CleanupModel
    @State private var hasFullDiskAccess = FullDiskAccess.isGranted

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DemoPageHead(
                    title: String(localized: "Cleanup"),
                    summary: Text("Find caches, logs and developer leftovers you can safely remove. ")
                        + Text("Nothing is removed until you review it.").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                )
                .padding(.bottom, -2)
                if !hasFullDiskAccess {
                    CleanupNote(
                        symbol: "lock.shield", tint: Theme.Palette.warning,
                        title: String(localized: "Grant Full Disk Access for a complete scan"),
                        message: String(localized: "Without it, macOS asks before App Updater can look in Downloads, Desktop and Documents.")
                    ) {
                        Button("Open Privacy Settings…", action: FullDiskAccess.openSettings)
                            .buttonStyle(.secondary).controlSize(.small)
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 22)
                }
                CleanupMinorHeader(
                    title: String(localized: "What a scan looks at"), count: CleanupCategory.allCases.count,
                    meta: model.lastScan.map {
                        String(localized: "Last scan \(RelativeDay.relative($0.date)) found \(CleanupFormat.bytes($0.bytes))")
                    }
                )
                .padding(.horizontal, 30)
                HStack(alignment: .top, spacing: 16) {
                    column(.safe, meta: String(localized: "Preselected after a scan"))
                    column(.review, meta: String(localized: "Never preselected"))
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
        }
    }

    private func column(_ kind: CleanupSectionKind, meta: String) -> some View {
        let categories = CleanupCategory.displayOrder.filter(kind.contains)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                CleanupSafetyLabel(kind: kind)
                Spacer()
                Text(meta).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
            }
            .padding(.horizontal, 2)
            VStack(spacing: 0) {
                ForEach(Array(categories.enumerated()), id: \.element) { index, category in
                    HStack(spacing: 10) {
                        CleanupGlyph(category: category, size: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(category.title).font(.system(size: 13, weight: .medium))
                            Text(category.summary).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .overlay(alignment: .top) { if index > 0 { DemoRowSeparator(leading: 48) } }
                }
            }
            .padding(.vertical, 4)
            .demoCard()
        }
        .frame(maxWidth: .infinity)
    }
}

/// `.ov-sec-h`: small section title with a count and a quiet note.
struct CleanupMinorHeader: View {
    let title: String
    var count: Int?
    var meta: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            if let count { Text("\(count)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Palette.textTertiary) }
            Spacer(minLength: 0)
            if let meta { Text(meta).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary) }
        }
        .padding(.bottom, 8)
    }
}

/// Scanning state: progress, what was found so far and every category's status.
struct CleanupScanningView: View {
    let model: CleanupModel

    private var fraction: Double {
        if case .scanning(let progress, _) = model.state { return progress }
        return 0
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DemoPageHead(
                    title: String(localized: "Cleanup"),
                    summary: Text("Scanning your Mac. ")
                        + Text("Nothing is removed until you review it.").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                )
                .padding(.bottom, -2)
                CleanupProgressCard(
                    title: String(localized: "Scanning…"),
                    detail: Text(fraction.formatted(.percent.precision(.fractionLength(0)))),
                    trailing: Text("Found ") + Text(CleanupFormat.bytes(model.scannedBytes))
                        .foregroundStyle(Theme.Palette.textPrimary).fontWeight(.semibold) + Text(" so far"),
                    fraction: fraction,
                    status: model.currentScanCategory.map {
                        Text("Looking through ") + Text($0.title).foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                    },
                    path: model.currentScanCategory?.location,
                    steps: CleanupCategory.allCases.map(scanStep),
                    columns: 2
                )
            }
        }
    }

    private func scanStep(_ category: CleanupCategory) -> CleanupStep {
        if let done = model.scannedCategories[category] {
            return CleanupStep(category: category, state: done.foundItems == 0 ? .empty : .done,
                               value: done.foundItems == 0 ? String(localized: "Nothing found") : CleanupFormat.bytes(done.foundBytes))
        }
        if category == model.currentScanCategory {
            return CleanupStep(category: category, state: .running, value: String(localized: "Scanning…"))
        }
        return CleanupStep(category: category, state: .waiting, value: String(localized: "Waiting"))
    }
}

/// Cleaning state: per-category progress while items move to the Trash.
struct CleanupCleaningView: View {
    let model: CleanupModel

    private var items: [CleanupItem] { model.cleaningItems }
    private var doneItems: [CleanupItem] { items.filter { model.cleanedItems[$0.id] != nil } }

    var body: some View {
        let total = items.reduce(0) { $0 + $1.sizeInBytes }
        let done = doneItems.reduce(0) { $0 + $1.sizeInBytes }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DemoPageHead(
                    title: String(localized: "Cleanup"),
                    summary: Text("Cleaning up **\(items.count) items**. Items moved to the Trash can be put back until you empty it.")
                )
                .padding(.bottom, -2)
                CleanupProgressCard(
                    title: String(localized: "Cleaning up…"),
                    detail: Text("\(doneItems.count) of \(items.count) items"),
                    trailing: Text(CleanupFormat.bytes(done)).foregroundStyle(Theme.Palette.textPrimary).fontWeight(.semibold)
                        + Text(" of \(CleanupFormat.bytes(total))"),
                    fraction: total > 0 ? Double(done) / Double(total) : 0,
                    status: model.currentCleaningItem.map {
                        Text("Removing ") + Text($0.displayName).foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
                            + Text(" from \($0.category.title)")
                    },
                    path: model.currentCleaningItem?.displayPath,
                    steps: categories.map(cleanStep),
                    columns: 1
                )
            }
        }
    }

    private var categories: [CleanupCategory] {
        // Trash first: it is deleted outright, the rest is moved in display order.
        let present = Set(items.map(\.category))
        return ([CleanupCategory.trash] + CleanupCategory.displayOrder.filter { $0 != .trash }).filter(present.contains)
    }

    private func cleanStep(_ category: CleanupCategory) -> CleanupStep {
        let members = items.filter { $0.category == category }
        let finished = members.filter { model.cleanedItems[$0.id] != nil }.count
        let size = CleanupFormat.bytes(members.reduce(0) { $0 + $1.sizeInBytes })
        if finished == members.count {
            let verb = category.isPermanent ? String(localized: "Deleted \(finished) of \(members.count)") : String(localized: "Moved \(finished) of \(members.count)")
            return CleanupStep(category: category, state: .done, value: "\(verb) · \(size)")
        }
        if members.contains(where: { $0 == model.currentCleaningItem }) {
            let running = category.isPermanent
                ? String(localized: "Deleting \(finished + 1) of \(members.count)")
                : String(localized: "Moving \(finished + 1) of \(members.count)")
            return CleanupStep(category: category, state: .running, value: running)
        }
        return CleanupStep(category: category, state: .waiting, value: String(localized: "\(members.count) items · \(size)"))
    }
}

/// One category line of a progress card.
struct CleanupStep: Identifiable {
    enum State { case done, running, waiting, empty }
    let category: CleanupCategory
    let state: State
    let value: String
    var id: CleanupCategory { category }
}

/// `.progress-card`: title, percentage, bar, current location and a grid of category steps.
private struct CleanupProgressCard: View {
    let title: String
    let detail: Text
    let trailing: Text
    let fraction: Double
    let status: Text?
    let path: String?
    let steps: [CleanupStep]
    let columns: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title).font(.system(size: 13, weight: .semibold))
                detail.font(.system(size: 12.5)).foregroundStyle(Theme.Palette.textSecondary)
                Spacer(minLength: 0)
                trailing.font(.system(size: 12.5)).foregroundStyle(Theme.Palette.textSecondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.Palette.track)
                    Capsule().fill(Theme.Palette.brand).frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 5)
            .padding(.top, 10)
            .padding(.bottom, 8)
            HStack(spacing: 10) {
                (status ?? Text(verbatim: " ")).font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                Spacer(minLength: 0)
                Text(path ?? "").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1).truncationMode(.middle)
            }
            stepGrid
                .padding(.top, 12)
                .padding(.horizontal, -18)
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 6, trailing: 18))
        .demoCard()
        .padding(.horizontal, 28)
        .padding(.bottom, 22)
    }

    private var stepGrid: some View {
        let rows = stride(from: 0, to: steps.count, by: columns).map { Array(steps[$0..<min($0 + columns, steps.count)]) }
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { index, step in
                        stepLine(step)
                            .overlay(alignment: .trailing) {
                                if columns > 1 && index == 0 { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
                            }
                    }
                    if row.count < columns { Color.clear.frame(maxWidth: .infinity) }
                }
            }
        }
        .padding(.vertical, 6)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private func stepLine(_ step: CleanupStep) -> some View {
        let isWaiting = step.state == .waiting
        return HStack(spacing: 10) {
            CleanupGlyph(category: step.category, size: 24).opacity(isWaiting ? 0.55 : 1)
            Text(step.category.title)
                .font(.system(size: 12.5, weight: step.state == .running ? .medium : .regular))
                .foregroundStyle(isWaiting ? Theme.Palette.textTertiary : Theme.Palette.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                if step.state == .running { ProgressView().controlSize(.mini) }
                Text(step.value)
                if step.state == .done {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.Palette.success)
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(valueTint(step.state))
            .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 40)
    }

    private func valueTint(_ state: CleanupStep.State) -> Color {
        switch state {
        case .done: Theme.Palette.textSecondary
        case .running: Theme.Palette.brand
        case .waiting, .empty: Theme.Palette.textTertiary
        }
    }
}
