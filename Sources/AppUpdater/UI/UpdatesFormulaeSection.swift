import AppUpdaterCore
import SwiftUI

/// Demo `[data-sec="cli"]`: Homebrew formulae as their own collapsible section on the Updates page,
/// in the same row grid as the apps ("Command Line Tools 4  brew upgrade ⌄").
struct UpdatesFormulaeSection: View {
    let model: FormulaeModel

    @AppStorage("updates.formulaeExpanded") private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            UpdatesSectionHeader(
                title: String(localized: "Command Line Tools"),
                count: model.formulae.count,
                meta: nil,
                selection: model.upgradable.isEmpty ? nil : model.selectionState(of: model.formulae),
                onToggleAll: { model.toggleAll(model.formulae) }
            ) {
                accessory
            }
            if isExpanded {
                ForEach(Array(model.formulae.enumerated()), id: \.element.id) { index, formula in
                    UpdatesFormulaRow(model: model, formula: formula, showsSeparator: index > 0)
                }
            }
        }
        .animation(Theme.Motion.content, value: isExpanded)
    }

    /// `.hint` + `.chev`: the command it runs and the collapse chevron.
    private var accessory: some View {
        HStack(spacing: 10) {
            Text(verbatim: "brew upgrade")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.Palette.textTertiary)
            Button { isExpanded.toggle() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .rotationEffect(.degrees(isExpanded ? 0 : -90))
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isExpanded ? String(localized: "Collapse") : String(localized: "Expand"))
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            if model.state == .loading {
                DemoSpinner()
            }
        }
    }
}

/// One formula in the demo `.row` grid: checkbox, cube glyph, mono name over its status,
/// version change, (no size from brew) and Upgrade on hover or "Pinned".
private struct UpdatesFormulaRow: View {
    let model: FormulaeModel
    let formula: OutdatedFormula
    let showsSeparator: Bool

    @State private var isHovered = false

    var body: some View {
        let isSelected = model.isSelected(formula)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: UpdatesTableMetrics.gap) {
            if model.canSelect(formula) {
                CleanupCheckbox(state: isSelected ? .all : .none) { model.toggleSelection(formula) }
            } else {
                Color.clear.frame(width: UpdatesTableMetrics.checkbox, height: UpdatesTableMetrics.checkbox)
            }
            DemoGlyph(symbol: "cube", size: UpdatesTableMetrics.icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: formula.name)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textPrimary)
                subline.font(.system(size: 11.5)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VersionChangeText.text(from: formula.installedVersion, to: formula.currentVersion)
                .font(.system(size: 12))
                .lineLimit(1)
                .frame(width: UpdatesTableMetrics.versionWidth, alignment: .leading)
            Color.clear.frame(width: UpdatesTableMetrics.sizeWidth, height: 1)
            action
                .fixedSize()
                .frame(width: UpdatesTableMetrics.actionWidth, alignment: .trailing)
        }
        .frame(height: UpdatesTableMetrics.rowHeight)
        .padding(.leading, UpdatesTableMetrics.leadingInset)
        .padding(.trailing, UpdatesTableMetrics.trailingInset)
        .background(shape.fill(isSelected ? Theme.Palette.selectionFill : (isHovered ? Theme.Palette.hoverFill : .clear)))
        .overlay(alignment: .top) {
            if showsSeparator && !isHovered && !isSelected {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5)
                    .padding(.leading, UpdatesTableMetrics.separatorInset)
                    .padding(.trailing, UpdatesTableMetrics.trailingInset)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }

    @ViewBuilder
    private var subline: some View {
        switch model.upgradeState(for: formula) {
        case .upgrading:
            Text(model.stage(for: formula) ?? String(localized: "Upgrading…")).foregroundStyle(Theme.Palette.textSecondary)
        case .failed(let message):
            Text(message).foregroundStyle(Theme.Palette.warning).help(message)
        default:
            Text("Homebrew formula").foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    @ViewBuilder
    private var action: some View {
        if formula.pinned {
            Label("Pinned", systemImage: "pin")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textTertiary)
        } else {
            switch model.upgradeState(for: formula) {
            case .upgrading:
                DemoSpinner(size: 14)
            case .queued:
                Text("Queued").font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textTertiary)
            case .upgraded:
                Label("Upgraded", systemImage: "checkmark")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.Palette.success)
            case .failed, nil:
                Button(String(localized: "Upgrade")) { Task { await model.upgrade(formula) } }
                    .buttonStyle(.secondary)
                    .controlSize(.small)
                    .disabled(model.isBatchRunning)
                    .opacity(isHovered ? 1 : 0)
            }
        }
    }
}
