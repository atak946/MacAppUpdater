import AppKit
import AppUpdaterCore
import SwiftUI

/// Demo `.frow-w`: checkbox · terminal glyph · mono name over what brew is doing · version change ·
/// status or action, with brew's own output (`.log`) folding out underneath.
struct FormulaeListRow: View {
    let formula: OutdatedFormula
    let model: FormulaeModel
    let isHovered: Bool

    /// Nil follows the state: the output opens while brew works on this formula and closes when done.
    @State private var logOverride: Bool?
    @State private var didCopy = false

    static let height: CGFloat = 54
    /// `.frow-w + .frow-w::before { left: 70px }`.
    static let separatorInset: CGFloat = 70

    private var state: FormulaeModel.UpgradeState? { model.upgradeState(for: formula) }
    private var lines: [String] { model.log(for: formula) }
    private var showsLog: Bool { !lines.isEmpty && (logOverride ?? (state == .upgrading)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                checkbox
                DemoGlyph(symbol: "terminal")
                nameColumn.frame(maxWidth: .infinity, alignment: .leading)
                VersionChangeText.text(from: formula.installedVersion, to: formula.currentVersion)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .frame(width: 196, alignment: .leading)
                actions.frame(width: 150, alignment: .trailing)
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .frame(minHeight: Self.height)
            if showsLog {
                FormulaeLogBox(name: formula.name, lines: lines, isLive: state == .upgrading)
                    .padding(EdgeInsets(top: -4, leading: Self.separatorInset, bottom: 10, trailing: 8))
                    .transition(.opacity)
            }
        }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(background))
        .contentShape(Rectangle())
        .onChange(of: state) { _, _ in logOverride = nil }
        .animation(Theme.Motion.hover, value: showsLog)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(formula.name), \(formula.installedVersion) to \(formula.currentVersion)")
    }

    private var background: Color {
        // Checkboxes are locked while a batch runs, so its picks no longer read as a selection.
        if model.isSelected(formula), !model.isBatchRunning { return Theme.Palette.selectionFill }
        return isHovered ? Theme.Palette.hoverFill : .clear
    }

    @ViewBuilder
    private var checkbox: some View {
        if model.canSelect(formula) {
            CleanupCheckbox(state: model.isSelected(formula) && !model.isBatchRunning ? .all : .none) { model.toggleSelection(formula) }
                .disabled(model.isBatchRunning)
                .opacity(model.isBatchRunning ? 0.4 : 1)
                .help(String(localized: "Select \(formula.name)"))
        } else {
            Color.clear.frame(width: 16, height: 16)
        }
    }

    private var nameColumn: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: formula.name)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            subline.font(.system(size: 11.5))
        }
    }

    @ViewBuilder
    private var subline: some View {
        switch state {
        case .queued:
            Label("Waiting in queue", systemImage: "clock")
                .labelStyle(FormulaeSmallLabelStyle())
                .foregroundStyle(Theme.Palette.textTertiary)
        case .upgrading:
            Text(verbatim: model.stage(for: formula) ?? String(localized: "Upgrading…"))
                .foregroundStyle(Theme.Palette.brand)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(model.stage(for: formula) ?? "")
        case .upgraded:
            Label("Upgraded to \(formula.currentVersion)", systemImage: "checkmark.circle")
                .labelStyle(FormulaeSmallLabelStyle())
                .foregroundStyle(Theme.Palette.success)
        case .failed(let message):
            Text(verbatim: message)
                .foregroundStyle(Theme.Palette.danger)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        case nil:
            if formula.pinned {
                (Text("Held back by brew pin · ")
                    + Text(verbatim: "brew unpin \(formula.name)").font(.system(size: 11, design: .monospaced)))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 4) {
            if !lines.isEmpty { logToggle }
            switch state {
            case .queued:
                FormulaePill(title: String(localized: "Queued"), symbol: "clock", style: .neutral)
            case .upgrading:
                FormulaePill(title: String(localized: "Upgrading"), symbol: nil, style: .running)
            case .upgraded:
                FormulaePill(title: String(localized: "Upgraded"), symbol: "checkmark", style: .done)
            case .failed:
                Button { Task { await model.upgrade(formula) } } label: {
                    Label("Retry", systemImage: "arrow.clockwise").labelStyle(FormulaeButtonLabelStyle())
                }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .disabled(model.isBatchRunning || formula.pinned)
            case nil:
                if formula.pinned { pinnedActions } else { upgradeButton }
            }
        }
    }

    private var upgradeButton: some View {
        Button("Upgrade") { Task { await model.upgrade(formula) } }
            .buttonStyle(.secondary)
            .controlSize(.small)
            .disabled(model.isBatchRunning)
            .opacity(isHovered ? 1 : 0)
            .help(String(localized: "Runs brew upgrade \(formula.name)"))
    }

    private var pinnedActions: some View {
        HStack(spacing: 4) {
            Label("Pinned", systemImage: "pin")
                .labelStyle(FormulaeSmallLabelStyle())
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textTertiary)
            Button(action: copyUnpin) {
                Image(systemName: didCopy ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.secondary)
            .controlSize(.small)
            .help(String(localized: "Copy brew unpin \(formula.name)"))
        }
    }

    private var logToggle: some View {
        let isOn = showsLog
        return Button { logOverride = !isOn } label: {
            Image(systemName: "terminal")
                .font(.system(size: 13))
                .foregroundStyle(isOn ? Theme.Palette.brand : Theme.Palette.textSecondary)
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isOn ? Theme.Palette.selectionFill : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isOn ? String(localized: "Hide brew output") : String(localized: "Show brew output"))
    }

    private func copyUnpin() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("brew unpin \(formula.name)", forType: .string)
        didCopy = true
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            didCopy = false
        }
    }
}

/// `.log`: brew's output for one formula, newest line kept in view while it runs.
struct FormulaeLogBox: View {
    let name: String
    let lines: [String]
    let isLive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: "brew upgrade \(name)")
                Spacer(minLength: 0)
                Text(isLive ? String(localized: "Live") : String(localized: "\(lines.count) lines"))
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Theme.Palette.textTertiary)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            Self.text(for: line)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .id(index)
                        }
                        if isLive {
                            Rectangle().fill(Theme.Palette.textSecondary).frame(width: 6, height: 12).id("caret")
                        }
                    }
                    .font(.system(size: 11, design: .monospaced))
                    .lineSpacing(4)
                    .textSelection(.enabled)
                }
                .scrollIndicators(.never)
                .frame(maxHeight: 128)
                .fixedSize(horizontal: false, vertical: true)
                .onAppear { scrollToEnd(proxy) }
                .onChange(of: lines.count) { _, _ in scrollToEnd(proxy) }
            }
        }
        .padding(EdgeInsets(top: 8, leading: 12, bottom: 10, trailing: 12))
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        guard !lines.isEmpty else { return }
        proxy.scrollTo(lines.count - 1, anchor: .bottom)
    }

    /// `.step` lines ("==> Upgrading node") get an accent arrow and the label colour; errors are red.
    static func text(for line: String) -> Text {
        if line.hasPrefix("==> ") {
            return Text(verbatim: "==> ").foregroundStyle(Theme.Palette.brand)
                + Text(verbatim: String(line.dropFirst(4))).fontWeight(.semibold).foregroundStyle(Theme.Palette.textPrimary)
        }
        if line.hasPrefix("Error:") {
            return Text(verbatim: line).foregroundStyle(Theme.Palette.danger)
        }
        return Text(verbatim: line).foregroundStyle(Theme.Palette.textSecondary)
    }
}

/// `.pill`: 20 pt capsule status.
struct FormulaePill: View {
    enum Style { case neutral, running, done }

    let title: String
    let symbol: String?
    let style: Style

    var body: some View {
        HStack(spacing: 4) {
            if style == .running {
                DemoSpinner(tint: Theme.Palette.brand)
            } else if let symbol {
                Image(systemName: symbol).font(.system(size: 9.5, weight: .bold))
            }
            Text(title)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(Capsule().fill(fill))
        .fixedSize()
    }

    private var tint: Color {
        switch style {
        case .neutral: Theme.Palette.textSecondary
        case .running: Theme.Palette.brand
        case .done: Theme.Palette.success
        }
    }

    private var fill: Color {
        switch style {
        case .neutral: Theme.Palette.sunken
        case .running: Theme.Palette.selectionFill
        case .done: Theme.Palette.success.opacity(0.1)
        }
    }
}

/// `.name small svg`: 12 pt icon, 5 pt gap.
struct FormulaeSmallLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 10.5, weight: .medium))
            configuration.title
        }
        .lineLimit(1)
    }
}

/// `.btn svg.i`: icon then title with the demo's 6 pt gap.
struct FormulaeButtonLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 11, weight: .medium))
            configuration.title
        }
    }
}
