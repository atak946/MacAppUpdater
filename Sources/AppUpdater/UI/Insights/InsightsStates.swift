import AppUpdaterCore
import SwiftUI

/// `.st-loading`: the page head, a progress card listing what is being measured, and skeleton rows.
/// With collector progress the card shows "31 done", "Now: <app>", the bar's fraction and a count per
/// measurement; without it the bar runs indeterminate.
struct InsightsLoadingView: View {
    let appCount: Int?
    var progress: InsightsProgress?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DemoPageHead(
                    title: String(localized: "Insights"),
                    summary: Text("Analyzing your apps… Warnings and sizes appear as soon as every app is measured.")
                )
                .padding(.bottom, -2)
                progressCard.padding(.horizontal, 28)
                skeleton.padding(.horizontal, 28).padding(.top, 22)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var title: String {
        guard let appCount, appCount > 0 else { return String(localized: "Analyzing apps") }
        return String(localized: "Analyzing \(appCount) apps")
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            bar
                .padding(.top, 10)
                .padding(.bottom, 8)
            HStack(spacing: 0) {
                measure(String(localized: "Bundle sizes"), count: progress?.sized, isFirst: true)
                measure(String(localized: "Launch dates"), count: progress?.launchDates, isFirst: false)
                measure(String(localized: "Signatures & architectures"), count: progress?.done, isFirst: false)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, -18)
            .overlay(alignment: .top) {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.horizontal, -18)
            }
            .padding(.top, 4)
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 8, trailing: 18))
        .demoCard()
    }

    /// `.pc-h`: "Analyzing 48 apps  31 done … Now: Parallels Desktop".
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            if let progress {
                Text("\(progress.done) done").monospacedDigit()
                Spacer(minLength: 0)
                if let current = progress.current {
                    (Text("Now: ") + Text(verbatim: current).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.Palette.textSecondary)
    }

    @ViewBuilder
    private var bar: some View {
        if let progress, progress.total > 0 {
            DeterminateBar(fraction: progress.fraction)
                .accessibilityLabel(String(localized: "Analyzing"))
                .accessibilityValue(Text("\(Int((progress.fraction * 100).rounded())) percent"))
        } else {
            IndeterminateBar()
        }
    }

    /// `.measures li`: a green check with the count when every app is measured, a spinner and
    /// "31 of 48" while some are left.
    private func measure(_ title: String, count: Int?, isFirst: Bool) -> some View {
        let total = progress?.total ?? 0
        let isDone = count.map { total > 0 && $0 >= total } ?? false
        return HStack(spacing: 8) {
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.Palette.success)
                    .frame(width: 14, height: 14)
            } else {
                InsightsSpinner()
            }
            Text(title).foregroundStyle(isDone ? Theme.Palette.textPrimary : Theme.Palette.textTertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if let count, total > 0 {
                Text(verbatim: isDone ? "\(total)" : String(localized: "\(count) of \(total)"))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 40)
        .overlay(alignment: .leading) {
            if !isFirst { Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5) }
        }
    }

    /// Name and detail bar widths of the three skeleton rows, as fractions.
    private static let skeletonWidths: [(CGFloat, CGFloat)] = [(0.38, 0.64), (0.30, 0.56), (0.44, 0.50)]

    private var skeleton: some View {
        VStack(spacing: 0) {
            ForEach(Array(Self.skeletonWidths.enumerated()), id: \.offset) { index, widths in
                if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                SkeletonRow(nameWidth: widths.0, detailWidth: widths.1)
            }
        }
        .demoCard()
    }
}

/// `.skel .sk`: 32 pt icon block, two text bars and a value bar.
private struct SkeletonRow: View {
    let nameWidth: CGFloat
    let detailWidth: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken).frame(width: 32, height: 32)
            GeometryReader { proxy in
                VStack(alignment: .leading, spacing: 6) {
                    bar.frame(width: proxy.size.width * nameWidth)
                    bar.frame(width: proxy.size.width * detailWidth)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 26)
            bar.frame(width: 80)
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
    }

    private var bar: some View {
        Capsule().fill(Theme.Palette.sunken).frame(height: 10)
    }
}

/// `.bar i { width: var(--w) }`: the accent fill grows with finished apps.
private struct DeterminateBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Theme.Palette.brand)
                .frame(width: proxy.size.width * CGFloat(min(max(fraction, 0), 1)))
        }
        .frame(height: 5)
        .background(Capsule().fill(Theme.Palette.track))
        .clipShape(Capsule())
        .animation(Theme.Motion.content, value: fraction)
    }
}

/// `.bar` without a known fraction: an accent segment sliding across the track.
private struct IndeterminateBar: View {
    @State private var phase: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Theme.Palette.brand)
                .frame(width: proxy.size.width * 0.35)
                .offset(x: (proxy.size.width * 1.35) * phase - proxy.size.width * 0.35)
        }
        .frame(height: 5)
        .background(Capsule().fill(Theme.Palette.track))
        .clipShape(Capsule())
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: false)) { phase = 1 }
        }
        .accessibilityLabel(String(localized: "Analyzing"))
    }
}

/// `.st-first`: nothing analyzed yet — what the page will show and one button to start (↩).
struct InsightsFirstRunView: View {
    let onAnalyze: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Image(systemName: "chart.bar")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(width: 44, height: 44)
                    .padding(.bottom, 14)
                Text("No insights yet")
                    .font(.system(size: 20, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text("Scan your applications to see disk usage, unused apps and compatibility warnings.")
                    .font(.system(size: 13.5))
                    .lineSpacing(3)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                    .padding(.top, 6)
                Button(action: onAnalyze) {
                    HStack(spacing: 6) {
                        Text("Analyze Apps")
                        ToolbarKeyCap(keys: "↩", isOnAccent: true)
                    }
                }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 18)
                HStack(alignment: .top, spacing: 12) {
                    whatCard("shield", String(localized: "Trust"), String(localized: "Broken signatures, changed developers and rejected updates."))
                    whatCard("cpu", String(localized: "Compatibility"), String(localized: "Intel-only apps and updates that need a newer macOS."))
                    whatCard("internaldrive", String(localized: "Space"), String(localized: "The largest apps and the ones you no longer open."))
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 26)
            }
            .padding(.top, 40)
            .padding(.bottom, 60)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center) { length, _ in length }
        }
    }

    private func whatCard(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(Theme.Palette.brand)
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Theme.Palette.textPrimary)
            Text(text)
                .font(.system(size: 12))
                .lineSpacing(2)
                .foregroundStyle(Theme.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
        .frame(width: 180, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .demoCard()
    }
}
