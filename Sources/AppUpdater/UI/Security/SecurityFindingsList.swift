import MaintenanceCore
import SwiftUI

/// The findings part of the page: red callouts, "Recommended", the hidden note and "All good".
struct SecurityFindingsList: View {
    let model: SecurityModel
    let content: SecurityPageContent
    let selection: SecuritySelection?
    @Binding var isAllGoodOpen: Bool
    let actions: SecurityListActions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if content.urgent.isEmpty && content.recommended.isEmpty {
                SecurityCalmCard(count: content.passing.count) { toggleAllGood() }
            }
            ForEach(content.urgent) { finding in
                SecurityCallout(finding: finding, model: model, isSelected: selection == .finding(finding.id))
                    .id(SecuritySelection.finding(finding.id))
                    .onTapGesture { actions.select(.finding(finding.id)) }
            }
            if !content.recommended.isEmpty { recommendedSection }
            if !model.hiddenFindings.isEmpty { hiddenNote }
            allGoodSection
        }
    }

    // MARK: Recommended

    private var recommendedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoSectionHead(
                title: String(localized: "Recommended"), count: content.recommended.count,
                meta: String(localized: "Worth doing when you have a minute")
            )
            rows(content.recommended)
                .demoCard()
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private func rows(_ findings: [SecurityFinding]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(findings.enumerated()), id: \.element.id) { index, finding in
                SecurityFindingRow(
                    finding: finding, model: model, isSelected: selection == .finding(finding.id),
                    showsSeparator: index > 0 && !isNeighbourOfSelection(findings, index), actions: actions
                )
                .id(SecuritySelection.finding(finding.id))
            }
        }
    }

    /// Separators next to the selected row disappear, like the demo's `.selected::before`.
    private func isNeighbourOfSelection(_ findings: [SecurityFinding], _ index: Int) -> Bool {
        [findings[index].id, findings[index - 1].id].contains { selection == .finding($0) }
    }

    // MARK: Hidden note

    private var hiddenNote: some View {
        let hidden = model.hiddenFindings
        let names = hidden.map(\.title).formatted(.list(type: .and))
        return HStack(spacing: 7) {
            Image(systemName: "eye.slash").font(.system(size: 12.5)).foregroundStyle(Theme.Palette.textTertiary)
            (Text(hidden.count == 1 ? "1 recommendation hidden" : "\(hidden.count) recommendations hidden")
                + Text(verbatim: " · \(names)").foregroundStyle(Theme.Palette.textTertiary))
                .lineLimit(1)
            DemoLinkButton(title: String(localized: "Show Again"), action: model.restoreDismissed)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.Palette.textSecondary)
        .padding(.horizontal, 30)
        .padding(.top, 10)
    }

    // MARK: All good

    private var allGoodSection: some View {
        let passing = content.passing
        return VStack(alignment: .leading, spacing: 0) {
            DemoSectionHead(
                title: String(localized: "All good"), count: passing.count,
                meta: String(localized: "\(passing.count) protections are on")
            )
            VStack(spacing: 0) {
                summaryRow(passing)
                if content.showsPassingRows {
                    rows(content.unknown + passing)
                        .overlay(alignment: .top) { DemoRowSeparator(leading: 72) }
                }
            }
            .demoCard()
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private func summaryRow(_ passing: [SecurityFinding]) -> some View {
        SecuritySummaryRow(
            names: passing.map(\.title).formatted(.list(type: .and)),
            isOpen: content.showsPassingRows,
            action: toggleAllGood
        )
    }

    private func toggleAllGood() {
        withAnimation(Theme.Motion.content) { isAllGoodOpen.toggle() }
    }
}

/// `.sumrow`: the folded list of passing checks.
private struct SecuritySummaryRow: View {
    let names: String
    let isOpen: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Color.clear.frame(width: 14)
                DemoGlyph(symbol: "checkmark.shield", tint: Theme.Palette.success)
                Text(names)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(isOpen ? LocalizedStringKey("Hide") : LocalizedStringKey("Show")).font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .rotationEffect(.degrees(isOpen ? 0 : -90))
                    .frame(width: 14)
            }
            .padding(.leading, 14)
            .padding(.trailing, 12)
            .frame(height: 50)
            .background(isHovered ? Theme.Palette.hoverFill : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

/// `.calm`: the all-clear card that replaces the red callout.
private struct SecurityCalmCard: View {
    let count: Int
    let onShowChecks: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            DemoGlyph(symbol: "checkmark.shield", size: 40, tint: Theme.Palette.success)
            VStack(alignment: .leading, spacing: 2) {
                Text("All \(count) protections are on").font(.system(size: 13.5, weight: .semibold))
                Text("App Updater checks again every day, and right after you change something in System Settings.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Show Checks", action: onShowChecks).buttonStyle(.secondary)
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 16))
        .background(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous).fill(Theme.Palette.card))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                .strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 0.5)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }
}

/// `.callout.sec`: a high-severity protection that is off.
private struct SecurityCallout: View {
    let finding: SecurityFinding
    let model: SecurityModel
    let isSelected: Bool

    var body: some View {
        let guidance = finding.guidance
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(spacing: 14) {
            DemoGlyph(symbol: finding.glyph, size: 40, tint: Theme.Palette.danger)
                .frame(maxHeight: .infinity, alignment: .top)
            VStack(alignment: .leading, spacing: 0) {
                Label("Needs action", systemImage: "exclamationmark.shield")
                    .labelStyle(SecurityEyebrowLabelStyle())
                    .padding(.bottom, 3.5)
                Text(finding.facts.hasSuffix(".") ? String(finding.facts.dropLast()) : finding.facts)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .padding(.vertical, 1.25)
                Text(guidance.risk)
                    .font(.system(size: 12))
                    .lineSpacing(3)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(maxWidth: 420, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .trailing, spacing: 6) {
                if let title = guidance.actionTitle {
                    Button { model.openSettings(guidance.settingsURL) } label: {
                        Label(title, systemImage: "gearshape").labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(.primary)
                }
                if let url = guidance.learnMoreURL {
                    DemoLinkButton(title: String(localized: "Learn More"), isExternal: true) { SecurityModel.open(url) }
                }
            }
            .frame(maxHeight: .infinity)
        }
        // Children may fill the row height, which is the text column's natural height.
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 16))
        .background(shape.fill(Theme.Palette.dangerFill))
        .overlay(shape.strokeBorder(Theme.Palette.danger.opacity(isSelected ? 0.45 : 0), lineWidth: 1))
        .overlay(shape.strokeBorder(Theme.Palette.dangerLine, lineWidth: 0.5))
        .contentShape(shape)
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }
}

/// `.eyebrow`: small red label with its icon.
private struct SecurityEyebrowLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 11.5, weight: .medium))
            configuration.title
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(Theme.Palette.danger)
    }
}
