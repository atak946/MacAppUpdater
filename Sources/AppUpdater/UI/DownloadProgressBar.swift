import SwiftUI

/// Download progress: a flat accent fill on a sunken track, amount and percent above it and
/// speed / time left below (large style).
/// Without a known size the bar shows a sliding indeterminate segment.
struct DownloadProgressBar: View {
    enum Style {
        /// Update rows: thin bar, one caption line.
        case compact
        /// Detail window banner: thicker bar, big percent, speed and ETA.
        case large
    }

    let status: DownloadStatus?
    var style: Style = .compact

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var barHeight: CGFloat { style == .large ? 6 : 4 }

    var body: some View {
        VStack(alignment: .leading, spacing: style == .large ? 6 : 3) {
            labels
            bar
            if style == .large, let rate = status?.rate {
                Text(rate)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .contentTransition(.numericText())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Download progress"))
        .accessibilityValue(Text(accessibilityValue))
    }

    private var labels: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(status?.amount ?? String(localized: "Connecting…"))
                .font((style == .large ? Font.callout : .caption).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .lineLimit(1)
            if style == .compact, let rate = status?.rate {
                Text(rate)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let fraction = status?.fraction {
                Text(fraction, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: style == .large ? 13 : 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .contentTransition(.numericText())
            }
        }
    }

    /// The fill sits inside the track; the indeterminate segment is clipped to it.
    private var bar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                track
                if let fraction = status?.fraction {
                    determinateFill(width: max(barHeight, proxy.size.width * min(max(fraction, 0), 1)))
                } else {
                    IndeterminateSegment(height: barHeight, animated: !reduceMotion)
                        .clipShape(Capsule())
                }
            }
        }
        .frame(height: barHeight)
        .animation(Theme.Motion.content, value: status?.fraction)
    }

    /// Flat sunken groove.
    private var track: some View {
        Capsule().fill(Theme.Palette.sunken)
    }

    private func determinateFill(width: CGFloat) -> some View {
        Capsule()
            .fill(Theme.Palette.brand)
            .frame(width: width)
    }

    private var accessibilityValue: String {
        let percent = status?.fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) }
        return [percent, status?.summary].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Sliding segment for downloads whose size is unknown.
private struct IndeterminateSegment: View {
    let height: CGFloat
    let animated: Bool

    @State private var offset: CGFloat = -0.35

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Theme.Palette.brand)
                .frame(width: proxy.size.width * 0.35, height: height)
                .offset(x: (animated ? offset : 0.3) * proxy.size.width)
                .onAppear {
                    guard animated else { return }
                    withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { offset = 0.65 }
                }
        }
    }
}

#Preview {
    VStack(spacing: 24) {
        DownloadProgressBar(status: nil)
        DownloadProgressBar(
            status: DownloadStatus(
                progress: .init(receivedBytes: 640_000_000, expectedBytes: 1_524_936_162),
                startedAt: .now.addingTimeInterval(-40)
            ),
            style: .large
        )
    }
    .padding()
    .frame(width: 420)
}
