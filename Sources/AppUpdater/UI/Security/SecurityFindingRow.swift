import MaintenanceCore
import SwiftUI

/// `.frow`: one check or the leftover-permissions summary inside a grouped card. Buttons show on
/// hover or selection; the trailing state ("On", "Couldn't check") always shows.
struct SecurityFindingRow: View {
    let finding: SecurityFinding
    let model: SecurityModel
    let isSelected: Bool
    let showsSeparator: Bool
    let actions: SecurityListActions

    @State private var isHovered = false

    private var areButtonsVisible: Bool { isHovered || isSelected }

    var body: some View {
        HStack(spacing: 12) {
            severity.frame(width: 14)
            DemoGlyph(symbol: finding.glyph)
            VStack(alignment: .leading, spacing: 1) {
                Text(finding.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                subtitle
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
            Image(systemName: "chevron.right")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(isSelected ? Theme.Palette.brand : Theme.Palette.textTertiary)
                .frame(width: 14)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(minHeight: 54)
        .background(background)
        .overlay(alignment: .top) {
            if showsSeparator && !isHovered && !isSelected { DemoRowSeparator(leading: 72) }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { actions.select(.finding(finding.id)) }
    }

    private var background: Color {
        if isSelected { return Theme.Palette.selectionFill }
        return isHovered ? Theme.Palette.hoverFill : .clear
    }

    @ViewBuilder
    private var severity: some View {
        switch finding.tier {
        case .needsAction: DemoSeverityDot(tint: Theme.Palette.danger)
        case .recommended: DemoSeverityDot(tint: Theme.Palette.warning)
        case .unknown: DemoSeverityDot(tint: Theme.Palette.textTertiary, isRing: true)
        case .ok:
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.Palette.success)
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        switch finding.source {
        case .check:
            Text(finding.facts).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
        case .leftoverPermissions(let entries):
            HStack(spacing: 5) {
                SecurityIconStack(entries: entries, model: model)
                Text(finding.facts)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch finding.tier {
        case .recommended:
            HStack(spacing: 6) {
                Button("Hide") { actions.hide(finding) }
                    .buttonStyle(.plainText)
                    .help("Hide this recommendation. You can show it again below.")
                primaryButton
            }
            .controlSize(.small)
            .opacity(areButtonsVisible ? 1 : 0)
        case .unknown:
            HStack(spacing: 6) {
                Button("Open Settings") { model.openSettings(finding.guidance.settingsURL) }
                    .buttonStyle(.secondary)
                    .controlSize(.small)
                    .opacity(areButtonsVisible ? 1 : 0)
                Text("Couldn't check").font(.system(size: 12)).foregroundStyle(Theme.Palette.textTertiary)
            }
        case .ok, .needsAction:
            HStack(spacing: 4) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                Text(finding.checkKind?.secureWord ?? String(localized: "On"))
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.Palette.success)
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch finding.source {
        case .leftoverPermissions:
            Button("Review", action: actions.reviewPermissions).buttonStyle(.secondary)
        case .check:
            if let title = finding.guidance.actionTitle {
                Button(title) { model.openSettings(finding.guidance.settingsURL) }.buttonStyle(.secondary)
            }
        }
    }
}

/// `.mini-stack`: overlapping 18 pt icons of the apps holding leftover permissions.
struct SecurityIconStack: View {
    let entries: [PermissionEntry]
    let model: SecurityModel

    var body: some View {
        let unique = Dictionary(grouping: entries, by: \.client).compactMap { $0.value.first }
            .sorted { $0.appName < $1.appName }
        HStack(spacing: -4) {
            ForEach(unique.prefix(5), id: \.client) { entry in
                Image(nsImage: model.icon(for: entry))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 18, height: 18)
            }
        }
        .padding(.trailing, 2)
    }
}
