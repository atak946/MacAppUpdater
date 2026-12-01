import AppKit
import AppUpdaterCore
import SwiftUI

/// `.filterbar`: All / Upgradable / Pinned with counts, and the brew command as a quiet hint.
struct FormulaeFilterBar: View {
    @Binding var filter: FormulaFilter
    let counts: (FormulaFilter) -> Int

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(FormulaFilter.allCases, id: \.self) { option in
                    segment(option)
                }
            }
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.Palette.track))
            Spacer(minLength: 0)
            Text(verbatim: "brew upgrade <formula>")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.Palette.textTertiary)
        }
        .padding(.horizontal, 28)
    }

    private func segment(_ option: FormulaFilter) -> some View {
        let isOn = option == filter
        return Button { filter = option } label: {
            HStack(spacing: 5) {
                Text(option.title).fontWeight(.medium)
                    .foregroundStyle(isOn ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                Text(verbatim: "\(counts(option))")
                    .foregroundStyle(isOn ? Theme.Palette.textSecondary : Theme.Palette.textTertiary)
            }
            .font(.system(size: 12).monospacedDigit())
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Theme.Palette.control)
                        .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// `.section`: "☐ Upgradable 6 hint" over its rows, separators hidden next to a hovered or selected row.
struct FormulaeSection: View {
    let model: FormulaeModel
    let title: String
    let hint: String
    let formulae: [OutdatedFormula]

    @State private var hovered: OutdatedFormula.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(Array(formulae.enumerated()), id: \.element.id) { index, formula in
                FormulaeListRow(formula: formula, model: model, isHovered: hovered == formula.id)
                    .onHover { inside in
                        if inside { hovered = formula.id } else if hovered == formula.id { hovered = nil }
                    }
                    .overlay(alignment: .top) {
                        if index > 0, !isQuiet(formula), !isQuiet(formulae[index - 1]) {
                            DemoRowSeparator(leading: FormulaeListRow.separatorInset).padding(.trailing, 8)
                        }
                    }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private func isQuiet(_ formula: OutdatedFormula) -> Bool {
        hovered == formula.id || (model.isSelected(formula) && !model.isBatchRunning)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if formulae.contains(where: model.canSelect) {
                CleanupCheckbox(state: model.selectionState(of: formulae) == .all && !model.isBatchRunning ? .all : .none) {
                    model.toggleAll(formulae)
                }
                .disabled(model.isBatchRunning)
                .opacity(model.isBatchRunning ? 0.4 : 1)
                .help(String(localized: "Select all in \(title)"))
            } else {
                Color.clear.frame(width: 15, height: 15)
            }
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.Palette.textPrimary)
            Text(verbatim: "\(formulae.count)")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.Palette.textTertiary)
            Text(hint).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .frame(height: 30)
    }
}

/// `.state-card`: up to date, Homebrew missing, or the check failed.
struct FormulaeStateCard: View {
    enum Kind {
        case upToDate
        case noHomebrew
        case failed(String)
    }

    let kind: Kind
    let onRecheck: () -> Void

    static let installCommand = #"/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)""#
    private static let brewURL = URL(string: "https://brew.sh")

    @State private var didCopy = false

    var body: some View {
        VStack(spacing: 4) {
            emblem.padding(.bottom, 10)
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .tracking(-0.16)
                .foregroundStyle(Theme.Palette.textPrimary)
            message
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
            extra
        }
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 48, leading: 24, bottom: 44, trailing: 24))
        .demoCard()
        .padding(.horizontal, 28)
        .padding(.top, 4)
    }

    private var title: String {
        switch kind {
        case .upToDate: String(localized: "All tools up to date")
        case .noHomebrew: String(localized: "Homebrew isn’t installed")
        case .failed: String(localized: "Couldn’t check formulae")
        }
    }

    @ViewBuilder
    private var message: some View {
        switch kind {
        case .upToDate:
            Text("No outdated Homebrew formulae. App Updater checks again with your apps.")
        case .noHomebrew:
            Text("Command line tools are updated through Homebrew, the free package manager for macOS. Install it, then come back here.")
        case .failed:
            Text(verbatim: "brew outdated").font(.system(size: 12, design: .monospaced))
                + Text(" stopped with an error. Another Homebrew process may still be running.")
        }
    }

    private var emblem: some View {
        let (symbol, tint): (String, Color?) = switch kind {
        case .upToDate: ("checkmark.circle", Theme.Palette.success)
        case .noHomebrew: ("terminal", nil)
        case .failed: ("exclamationmark.triangle", Theme.Palette.warning)
        }
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return Image(systemName: symbol)
            .font(.system(size: 21))
            .foregroundStyle(tint ?? Theme.Palette.textSecondary)
            .frame(width: 48, height: 48)
            .background(shape.fill(tint.map { $0.opacity(0.1) } ?? Theme.Palette.sunken))
            .overlay(shape.strokeBorder(tint == nil ? Theme.Palette.hairline : .clear, lineWidth: 0.5))
    }

    @ViewBuilder
    private var extra: some View {
        switch kind {
        case .upToDate:
            Button(action: onRecheck) {
                Label("Check Again", systemImage: "arrow.clockwise").labelStyle(FormulaeButtonLabelStyle())
            }
            .buttonStyle(.secondary)
            .padding(.top, 14)
        case .noHomebrew:
            noHomebrewExtra
        case .failed(let error):
            Text(verbatim: error)
                .font(.system(size: 11, design: .monospaced))
                .lineSpacing(3)
                .foregroundStyle(Theme.Palette.textSecondary)
                .textSelection(.enabled)
                .frame(maxWidth: 436, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            Button("Try Again", action: onRecheck).buttonStyle(.primary).padding(.top, 14)
        }
    }

    private var noHomebrewExtra: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    if let url = Self.brewURL { NSWorkspace.shared.open(url) }
                } label: {
                    Label("Get Homebrew at brew.sh", systemImage: "globe").labelStyle(FormulaeButtonLabelStyle())
                }
                .buttonStyle(.primary)
                Button("Check Again", action: onRecheck).buttonStyle(.secondary)
            }
            .padding(.top, 14)
            Text("Or paste this into Terminal")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textTertiary)
                .padding(.top, 18)
            HStack(spacing: 8) {
                Text(verbatim: Self.installCommand)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: copyCommand) {
                    Label(didCopy ? String(localized: "Copied") : String(localized: "Copy"),
                          systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .labelStyle(FormulaeButtonLabelStyle())
                }
                .buttonStyle(.secondary)
                .controlSize(.small)
            }
            .padding(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 6))
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
            .frame(maxWidth: 520)
            .padding(.top, 6)
        }
    }

    private func copyCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.installCommand, forType: .string)
        didCopy = true
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            didCopy = false
        }
    }
}

/// Loading: a skeleton section while `brew outdated` runs.
struct FormulaeSkeleton: View {
    @State private var isDim = false
    private static let widths: [CGFloat] = [110, 70, 130, 90, 60, 100]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            bar(width: 90).padding(.leading, 10).frame(height: 30)
            ForEach(Array(Self.widths.enumerated()), id: \.offset) { _, width in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.sunken).frame(width: 15, height: 15)
                        .frame(width: 16)
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.sunken)
                        .frame(width: 32, height: 32).opacity(isDim ? 0.45 : 1)
                    bar(width: width).frame(maxWidth: .infinity, alignment: .leading)
                    bar(width: 120).frame(width: 196, alignment: .leading)
                    Color.clear.frame(width: 150, height: 1)
                }
                .padding(.leading, 10)
                .padding(.trailing, 8)
                .frame(height: 54)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isDim)
        .onAppear { isDim = true }
        .accessibilityLabel(Text("Loading"))
    }

    private func bar(width: CGFloat) -> some View {
        Capsule().fill(Theme.Palette.sunken).frame(width: width, height: 9).opacity(isDim ? 0.45 : 1)
    }
}

/// `.selbar`: floating bar while formulae are checked.
struct FormulaeSelectionBar: View {
    let selected: [OutdatedFormula]
    let onUpgrade: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            (Text("\(selected.count) selected").fontWeight(.semibold)
                + Text(verbatim: " · \(selected.map(\.name).joined(separator: ", "))")
                .foregroundStyle(Theme.Palette.textSecondary))
                .font(.system(size: 13))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .padding(.trailing, 8)
            Button(action: onUpgrade) {
                HStack(spacing: 6) {
                    Text("Upgrade")
                    ToolbarKeyCap(keys: "⌘U", isOnAccent: true)
                }
            }
            .buttonStyle(.primary)
            .controlSize(.small)
            .keyboardShortcut("u", modifiers: .command)
            Rectangle().fill(Theme.Palette.hairlineStrong).frame(width: 0.5, height: 18).padding(.horizontal, 4)
            Button(action: onClear) {
                HStack(spacing: 6) {
                    Text("Clear")
                    ToolbarKeyCap(keys: "esc")
                }
            }
            .buttonStyle(.plainText)
            .controlSize(.small)
            .keyboardShortcut(.cancelAction)
        }
        .padding(EdgeInsets(top: 5, leading: 14, bottom: 5, trailing: 5))
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.Palette.glass))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.Palette.floatingLine, lineWidth: 0.5))
        .shadow(color: Theme.Palette.floatingShadow, radius: 18, y: 12)
        .frame(maxWidth: 640)
        .fixedSize()
    }
}
