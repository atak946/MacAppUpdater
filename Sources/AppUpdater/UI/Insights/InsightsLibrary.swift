import AppUpdaterCore
import SwiftUI

/// Where the space goes: the largest apps as a table (`.lib`), then apps not opened in 90+ days and
/// Intel-only apps side by side (`.lib-duo`). Rows open the app's details.
struct InsightsLibrary: View {
    let content: InsightsPageContent
    let onSelectApp: (InstalledApp) -> Void

    private var report: InsightsReport { content.report }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !report.largestApps.isEmpty {
                largest.padding(.top, 28).id(InsightsAnchor.largest)
            }
            HStack(alignment: .top, spacing: 16) {
                unused.id(InsightsAnchor.unused)
                intel.id(InsightsAnchor.intel)
            }
            .padding(.top, 24)
        }
        .padding(.horizontal, 20)
    }

    // MARK: Largest

    private var largest: some View {
        let full = content.fullReport
        let unusedIDs = Set(full.unusedApps.map(\.id))
        let maxSize = max(report.largestApps.compactMap(\.sizeInBytes).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(
                title: String(localized: "Largest apps"), count: report.largestApps.count,
                meta: String(localized: "\(full.totalApps) apps · \(InsightsStyle.bytes(full.totalSizeInBytes)) in total")
            )
            VStack(spacing: 0) {
                LargestHeader()
                ForEach(Array(report.largestApps.enumerated()), id: \.element.id) { index, insight in
                    if index > 0 { DemoRowSeparator(leading: 50) }
                    LargestRow(
                        insight: insight, fraction: Double(insight.sizeInBytes ?? 0) / Double(maxSize),
                        share: InsightsFormat.share(insight.sizeInBytes, of: full.totalSizeInBytes),
                        isUnused: unusedIDs.contains(insight.id), isLeader: index == 0
                    ) { onSelectApp(insight.app) }
                }
            }
            .demoCard()
        }
    }

    // MARK: Unused and Intel-only

    private var unused: some View {
        let bytes = report.unusedApps.reduce(Int64(0)) { $0 + ($1.sizeInBytes ?? 0) }
        return MiniList(
            title: String(localized: "Not opened in 90+ days"),
            apps: report.unusedApps,
            empty: String(localized: "Every app has been used recently."),
            footnote: Self.footnote(String(localized: "Removing them frees **\(InsightsStyle.bytes(bytes))** and ends their background updates.")),
            value: { InsightsFormat.longDay($0.lastUsedDate) },
            detail: { InsightsStyle.bytes($0.sizeInBytes) },
            onSelect: onSelectApp
        )
    }

    private var intel: some View {
        MiniList(
            title: String(localized: "Intel-only apps"),
            apps: report.intelOnlyApps,
            empty: String(localized: "Everything runs natively on Apple Silicon."),
            footnote: Self.footnote(String(localized: "Rosetta 2 is fully available only **through macOS 27**.")),
            value: { InsightsStyle.bytes($0.sizeInBytes) },
            detail: { String(localized: "Last opened \(InsightsFormat.shortDay($0.lastUsedDate))") },
            onSelect: onSelectApp
        )
    }

    /// `.mini-foot b`: bold runs in the primary label color, medium weight.
    private static func footnote(_ markdown: String) -> AttributedString {
        guard var text = try? AttributedString(markdown: markdown) else { return AttributedString(markdown) }
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].inlinePresentationIntent = nil
            text[run.range].font = Font.system(size: 11.5, weight: .medium)
            text[run.range].foregroundColor = Theme.Palette.textPrimary
        }
        return text
    }
}

/// `.ov-sec-h`: 13 pt title, count and a quiet trailing meta, baseline aligned.
private struct LibrarySectionHead: View {
    let title: String
    let count: Int
    var meta: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Text("\(count)").font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.Palette.textTertiary)
            Spacer(minLength: 0)
            if let meta {
                Text(meta).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Column widths of `.lthead` / `.lrow`: 24 | 1fr | 190 | 98 | 62, gap 12, padding 0 14.
private enum LargestColumns {
    static let icon: CGFloat = 24
    static let share: CGFloat = 190
    static let used: CGFloat = 98
    static let size: CGFloat = 62
}

private struct LargestHeader: View {
    var body: some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: LargestColumns.icon, height: 1)
            Text("Application").frame(maxWidth: .infinity, alignment: .leading)
            Text("Share of all apps").frame(width: LargestColumns.share, alignment: .leading)
            Text("Last opened").frame(width: LargestColumns.used, alignment: .trailing)
            Text("Size").frame(width: LargestColumns.size, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.Palette.textTertiary)
        .padding(.horizontal, 14)
        .frame(height: 30)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

private struct LargestRow: View {
    let insight: AppInsight
    let fraction: Double
    let share: String
    let isUnused: Bool
    let isLeader: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(nsImage: InsightsStyle.icon(for: insight.app))
                    .resizable().interpolation(.high)
                    .frame(width: LargestColumns.icon, height: LargestColumns.icon)
                    .accessibilityHidden(true)
                HStack(spacing: 6) {
                    Text(insight.app.name).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary).lineLimit(1)
                    if isUnused { UnusedTag() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                shareBar
                Text(InsightsFormat.shortDay(insight.lastUsedDate))
                    .font(.system(size: 12))
                    .foregroundStyle(isUnused ? Theme.Palette.textSecondary : Theme.Palette.textTertiary)
                    .lineLimit(1)
                    .frame(width: LargestColumns.used, alignment: .trailing)
                Text(InsightsStyle.bytes(insight.sizeInBytes))
                    .font(.system(size: 12, weight: isLeader ? .medium : .regular).monospacedDigit())
                    .foregroundStyle(isLeader ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                    .lineLimit(1)
                    .frame(width: LargestColumns.size, alignment: .trailing)
            }
            .font(.system(size: 12.5))
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(isHovered ? Theme.Palette.hoverFill : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
        .accessibilityElement(children: .combine)
    }

    /// `.share`: neutral 4 pt bar scaled to the largest app, then the share of the library.
    private var shareBar: some View {
        HStack(spacing: 8) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.Palette.hairline)
                    Capsule().fill(Theme.Palette.textTertiary).frame(width: max(proxy.size.width * fraction, 2))
                }
            }
            .frame(height: 4)
            Text(share)
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 30, alignment: .trailing)
        }
        .frame(width: LargestColumns.share)
    }
}

/// `.tag`: small sunken label after a name.
private struct UnusedTag: View {
    var body: some View {
        Text("Unused")
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.horizontal, 5)
            .frame(height: 16)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.sunken))
    }
}

/// `.mini` card: 48 pt rows (28 pt icon, name over version, value over detail, chevron on hover) and a footnote.
private struct MiniList: View {
    let title: String
    let apps: [AppInsight]
    let empty: String
    let footnote: AttributedString
    let value: (AppInsight) -> String
    let detail: (AppInsight) -> String
    let onSelect: (InstalledApp) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: title, count: apps.count)
            VStack(spacing: 0) {
                if apps.isEmpty {
                    InsightsAllClear(message: empty)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(apps.enumerated()), id: \.element.id) { index, insight in
                            if index > 0 { DemoRowSeparator(leading: 52) }
                            MiniRow(insight: insight, value: value(insight), detail: detail(insight)) { onSelect(insight.app) }
                        }
                    }
                    .padding(.vertical, 2)
                    Text(footnote)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(EdgeInsets(top: 9, leading: 14, bottom: 10, trailing: 14))
                        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                }
            }
            .demoCard()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct MiniRow: View {
    let insight: AppInsight
    let value: String
    let detail: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(nsImage: InsightsStyle.icon(for: insight.app))
                    .resizable().interpolation(.high)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(insight.app.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.Palette.textPrimary)
                    Text(insight.app.shortVersion).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(value).font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                    Text(detail).font(.system(size: 11)).foregroundStyle(Theme.Palette.textTertiary)
                }
                .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(width: 12)
                    .opacity(isHovered ? 1 : 0)
            }
            .padding(.leading, 14)
            .padding(.trailing, 12)
            .frame(height: 48)
            .background(isHovered ? Theme.Palette.hoverFill : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.hover, value: isHovered)
        .accessibilityElement(children: .combine)
    }
}
