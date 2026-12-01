import AppUpdaterCore
import SwiftUI

/// Demo `.batch`: the one focal point while brew works — a progress ring, which tool is running and
/// what brew is doing, Stop, and the queue as a row of segments.
struct FormulaeBatchCard: View {
    let model: FormulaeModel

    private var total: Int { max(1, model.batchTotal) }
    private var position: Int { min(model.batchDone + 1, total) }
    private var current: OutdatedFormula? { model.currentFormula }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                ring
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .tracking(-0.07)
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .contentTransition(.numericText())
                    nowLine
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                stop
            }
            queue.padding(.leading, 36 + 14).padding(.top, 10)
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 16))
        .background(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous).fill(Theme.Palette.selectionFill))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                .strokeBorder(Theme.Palette.brand.opacity(0.26), lineWidth: 0.5)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    private var title: String {
        if model.isStopRequested {
            return current.map { String(localized: "Stopping after \($0.name)…") }
                ?? String(localized: "Stopping after the current tool…")
        }
        return String(localized: "Upgrading \(position) of \(total)…")
    }

    private var ring: some View {
        let fraction = (Double(model.batchDone) + (current == nil ? 0 : 0.6)) / Double(total)
        return ZStack {
            Circle().stroke(Theme.Palette.track, lineWidth: 3)
            Circle().trim(from: 0, to: fraction)
                .stroke(Theme.Palette.brand, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: fraction)
            Text(verbatim: "\(position)/\(total)")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.Palette.brand)
        }
        .frame(width: 30, height: 30)
        .frame(width: 36, height: 36)
    }

    @ViewBuilder
    private var nowLine: some View {
        if let current {
            (Text(verbatim: current.name).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.Palette.textPrimary)
                + Text(verbatim: " · \(model.stage(for: current) ?? "")").foregroundStyle(Theme.Palette.textSecondary))
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.tail)
        } else {
            Text("Finishing…").font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    private var stop: some View {
        HStack(spacing: 10) {
            Text(model.isStopRequested
                ? String(localized: "The rest go back to the list")
                : String(localized: "Finishes the current tool, cancels the rest"))
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textTertiary)
                .lineLimit(1)
            Button(action: model.stopBatch) {
                Label("Stop", systemImage: "stop").labelStyle(FormulaeButtonLabelStyle())
            }
            .buttonStyle(.secondary)
            .controlSize(.small)
            .disabled(model.isStopRequested)
            .help(String(localized: "Finishes the tool being upgraded and cancels the rest"))
        }
        .fixedSize()
    }

    private var queue: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(model.batchFormulae) { formula in
                FormulaeQueueSegment(name: formula.name, state: model.upgradeState(for: formula))
            }
        }
    }
}

/// One `.queue span`: a 4 pt bar and the formula's name with its mark.
private struct FormulaeQueueSegment: View {
    let name: String
    let state: FormulaeModel.UpgradeState?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.Palette.track)
                    Capsule().fill(barTint).frame(width: proxy.size.width * fill)
                }
            }
            .frame(height: 4)
            HStack(spacing: 4) {
                mark
                Text(verbatim: name).lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(labelTint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fill: CGFloat {
        switch state {
        case .upgraded: 1
        case .upgrading: 0.6
        default: 0
        }
    }

    private var barTint: Color { state == .upgraded ? Theme.Palette.success : Theme.Palette.brand }

    private var labelTint: Color {
        switch state {
        case .upgraded: Theme.Palette.success
        case .upgrading: Theme.Palette.textPrimary
        default: Theme.Palette.textTertiary
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch state {
        case .upgraded: Image(systemName: "checkmark").font(.system(size: 8.5, weight: .bold))
        case .upgrading: DemoSpinner(tint: Theme.Palette.brand)
        case .failed: Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
        default: EmptyView()
        }
    }
}
