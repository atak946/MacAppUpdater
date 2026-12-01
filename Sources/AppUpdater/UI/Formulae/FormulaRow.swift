import AppUpdaterCore
import SwiftUI

/// One outdated formula: checkbox, name and versions, what brew is doing right now, the action,
/// and brew's own output on demand. Shared by Command Line Tools and the Updates page.
struct FormulaRow: View {
    let formula: OutdatedFormula
    let model: FormulaeModel

    @State private var isHovered = false
    @State private var showsLog = false

    private var state: FormulaeModel.UpgradeState? { model.upgradeState(for: formula) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Spacing.m) {
                checkbox
                Image(systemName: "terminal")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.sunken))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(formula.name)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .lineLimit(1)
                        if formula.pinned { PinnedBadge() }
                    }
                    versionLine
                    statusLine
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                if !model.log(for: formula).isEmpty {
                    logToggle
                }
                action.fixedSize()
            }
            .padding(.vertical, Theme.Spacing.s)
            .padding(.horizontal, Theme.Spacing.m)
            if showsLog {
                FormulaLogView(lines: model.log(for: formula), isLive: state == .upgrading)
                    .padding(.leading, Theme.Spacing.m + 17 + Theme.Spacing.m)
                    .padding(.trailing, Theme.Spacing.m)
                    .padding(.bottom, Theme.Spacing.s)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .hoverHighlight(isHovered)
        .onHover { isHovered = $0 }
        .animation(Theme.Motion.content, value: state)
        .animation(Theme.Motion.content, value: showsLog)
        .onChange(of: state) { _, newState in
            // A failure is easier to understand with brew's words right there.
            if case .failed = newState { showsLog = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(formula.name), \(formula.installedVersion) to \(formula.currentVersion)")
    }

    @ViewBuilder
    private var checkbox: some View {
        if model.canSelect(formula) {
            CleanupCheckbox(state: model.isSelected(formula) ? .all : .none, tint: FormulaeView.accent) {
                model.toggleSelection(formula)
            }
            .disabled(model.isBatchRunning)
        } else {
            Color.clear.frame(width: 17, height: 17)
        }
    }

    private var versionLine: some View {
        HStack(spacing: 4) {
            Text(formula.installedVersion).foregroundStyle(Theme.Palette.textTertiary)
            Image(systemName: "arrow.right").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.Palette.textTertiary)
            Text(formula.currentVersion).fontWeight(.medium).foregroundStyle(Theme.Palette.success)
        }
        .font(.system(size: 11, design: .monospaced))
        .lineLimit(1)
    }

    /// What is happening now, in words: queued, brew's current step, done, or why it failed.
    @ViewBuilder
    private var statusLine: some View {
        switch state {
        case .queued:
            Label("Waiting in queue", systemImage: "clock")
                .font(.system(size: 11))
                .foregroundStyle(Theme.Palette.textTertiary)
        case .upgrading:
            Text(model.stage(for: formula) ?? String(localized: "Upgrading…"))
                .font(.system(size: 11))
                .foregroundStyle(FormulaeView.accent)
                .lineLimit(1)
                .truncationMode(.middle)
                .contentTransition(.opacity)
        case .upgraded:
            Label("Upgraded to \(formula.currentVersion)", systemImage: "checkmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(Theme.Palette.success)
        case .failed(let message):
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(Theme.Palette.danger)
                .lineLimit(2)
                .textSelection(.enabled)
        case nil:
            EmptyView()
        }
    }

    private var logToggle: some View {
        Button {
            showsLog.toggle()
        } label: {
            Image(systemName: showsLog ? "text.alignleft" : "terminal")
        }
        .buttonStyle(IconButtonStyle())
        .help(showsLog ? String(localized: "Hide brew output") : String(localized: "Show brew output"))
    }

    @ViewBuilder
    private var action: some View {
        switch state {
        case .queued:
            StatusPill(title: String(localized: "Queued"), symbol: "clock", tint: Theme.Palette.textSecondary)
        case .upgrading:
            ProgressView().controlSize(.small).tint(.white)
        case .upgraded:
            StatusPill(title: String(localized: "Upgraded"), symbol: "checkmark", tint: Theme.Palette.success)
        case .failed:
            Button {
                Task { await model.upgrade(formula) }
            } label: {
                Label("Retry", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.secondary(tint: Theme.Palette.warning))
            .controlSize(.small)
            .disabled(model.isBatchRunning || formula.pinned)
        case nil:
            Button("Upgrade") { Task { await model.upgrade(formula) } }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .disabled(model.isBatchRunning || formula.pinned)
                .help(formula.pinned
                    ? String(localized: "Pinned — run `brew unpin \(formula.name)` first")
                    : String(localized: "Runs brew upgrade \(formula.name)"))
        }
    }
}

/// brew's output in a small terminal-style box that follows the newest line while it runs.
struct FormulaLogView: View {
    let lines: [String]
    let isLive: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        Text(line)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(line.hasPrefix("==> ") ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                            .fontWeight(line.hasPrefix("==> ") ? .semibold : .regular)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(index)
                    }
                }
                .padding(Theme.Spacing.s)
                .textSelection(.enabled)
            }
            .frame(maxHeight: 160)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.s).fill(Theme.Palette.sunken))
            .onChange(of: lines.count) { _, count in
                guard isLive, count > 0 else { return }
                proxy.scrollTo(count - 1, anchor: .bottom)
            }
            .onAppear { if !lines.isEmpty { proxy.scrollTo(lines.count - 1, anchor: .bottom) } }
        }
    }
}

struct PinnedBadge: View {
    var body: some View {
        Label("Pinned", systemImage: "pin.fill")
            .labelStyle(.titleAndIcon)
            .font(.system(size: 9, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Theme.Palette.pressedFill))
            .overlay(Capsule().strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
            .fixedSize()
    }
}

/// Overall progress of an "Upgrade Selected / All" run, with Stop.
struct FormulaBatchBanner: View {
    let model: FormulaeModel

    var body: some View {
        if model.isBatchRunning {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                HStack {
                    ProgressView().controlSize(.small).tint(.white)
                    Text(model.isStopRequested
                        ? String(localized: "Stopping after the current tool…")
                        : String(localized: "Upgrading \(min(model.batchDone + 1, model.batchTotal)) of \(model.batchTotal)…"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .contentTransition(.numericText())
                    Spacer()
                    Button("Stop") { model.stopBatch() }
                        .buttonStyle(.secondary)
                        .controlSize(.small)
                        .disabled(model.isStopRequested)
                        .help(String(localized: "Finishes the tool being upgraded and cancels the rest"))
                }
                ProgressView(value: Double(model.batchDone), total: Double(max(1, model.batchTotal)))
                    .tint(FormulaeView.accent)
            }
            .padding(Theme.Spacing.m)
            .surface(.raised, radius: Theme.Radius.m)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

/// "Upgrade Selected (N)" once something is checked, otherwise "Upgrade All".
struct FormulaUpgradeButton: View {
    let model: FormulaeModel
    var controlSize: ControlSize = .regular
    /// Primary on the Command Line Tools page; quiet where the page already has a primary action.
    var isProminent = true

    var body: some View {
        let selected = model.selectedFormulae
        if isProminent {
            button(selected).buttonStyle(.primary)
        } else {
            button(selected).buttonStyle(.secondary)
        }
    }

    private func button(_ selected: [OutdatedFormula]) -> some View {
        Button {
            Task { selected.isEmpty ? await model.upgradeAll() : await model.upgradeSelected() }
        } label: {
            Label(
                selected.isEmpty ? String(localized: "Upgrade All") : String(localized: "Upgrade Selected (\(selected.count))"),
                systemImage: "arrow.down.circle"
            )
        }
        .controlSize(controlSize)
        .disabled(model.isBusy || model.upgradable.isEmpty)
        .help(selected.isEmpty
            ? String(localized: "Runs brew upgrade for every unpinned formula, one at a time")
            : String(localized: "Runs brew upgrade for the checked formulae, one at a time"))
    }
}

/// The rows in one card, with a check-all header.
struct FormulaListCard: View {
    let model: FormulaeModel
    let formulae: [OutdatedFormula]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Spacing.m) {
                CleanupCheckbox(state: model.selectionState(of: formulae), tint: FormulaeView.accent) {
                    model.toggleAll(formulae)
                }
                .disabled(model.isBatchRunning)
                Text(model.selection.isEmpty
                    ? String(localized: "Select tools to upgrade only those")
                    : String(localized: "\(model.selection.count) selected"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.selection.isEmpty ? Theme.Palette.textTertiary : Theme.Palette.textPrimary)
                Spacer()
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            GlassDivider()
            ForEach(Array(formulae.enumerated()), id: \.element.id) { index, formula in
                if index > 0 {
                    GlassDivider(leadingInset: 90)
                }
                FormulaRow(formula: formula, model: model)
            }
        }
        .padding(Theme.Spacing.xs)
        .surface(.raised)
    }
}
