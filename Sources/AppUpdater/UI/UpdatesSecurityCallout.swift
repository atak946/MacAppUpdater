import AppUpdaterCore
import SwiftUI

/// Demo `.callout`: a security fix pulled out of the list — checkbox, icon, "Security update",
/// what it fixes, version · CVE · size, and "Update Now".
struct UpdatesSecurityCallout: View {
    let update: AvailableUpdate
    let viewModel: UpdatesViewModel
    @Binding var selection: Set<AvailableUpdate.ID>
    var isFocused = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(spacing: 14) {
            checkbox
            Image(nsImage: viewModel.icon(for: update.app))
                .resizable()
                .interpolation(.high)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 0) {
                Label("Security update", systemImage: "shield.lefthalf.filled")
                    .labelStyle(CalloutEyebrowLabelStyle())
                    .padding(.bottom, 2)
                Text(viewModel.isActivelyExploited(update)
                    ? String(localized: "\(update.app.name) fixes a vulnerability that is being exploited")
                    : String(localized: "\(update.app.name) fixes a security issue"))
                    .font(.system(size: 13.5, weight: .semibold))
                    .tracking(-0.07)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                meta.padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            UpdateRowView(update: update, viewModel: viewModel)
                .tableActionOnly(title: String(localized: "Update Now"))
                .fixedSize()
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 16))
        .background(shape.fill(Theme.Palette.dangerFill))
        .overlay(shape.strokeBorder(Theme.Palette.focusRing, lineWidth: isFocused ? 1.5 : 0))
        .overlay(shape.strokeBorder(Theme.Palette.dangerLine, lineWidth: 0.5))
        .contentShape(shape)
    }

    @ViewBuilder
    private var checkbox: some View {
        if UpdatesListView.isSelectable(viewModel.installState(for: update)) {
            CleanupCheckbox(state: selection.contains(update.id) ? .all : .none) {
                selection = selection.contains(update.id) ? selection.subtracting([update.id]) : selection.union([update.id])
            }
            .help(String(localized: "Select \(update.app.name)"))
        } else {
            Color.clear.frame(width: UpdatesTableMetrics.checkbox, height: UpdatesTableMetrics.checkbox)
        }
    }

    /// `.meta`: "131.0.6778.86 → …108 · CVE-2026-11742 · 128 MB", 10 pt apart.
    private var meta: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VersionChangeText.text(from: update.app.shortVersion, to: update.newVersion)
            if let cves = update.securityInfo?.cveIDs, let first = cves.first {
                dot
                Text(verbatim: cves.count > 1 ? "\(first) +\(cves.count - 1)" : first)
                    .help(cves.joined(separator: ", "))
            }
            if let size = viewModel.downloadSizeText(for: update) {
                dot
                Text(size)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.Palette.textSecondary)
        .lineLimit(1)
    }

    private var dot: some View { Text(verbatim: "·") }
}

/// `.eyebrow`: 11.5 pt semibold red label after a 13 pt icon.
private struct CalloutEyebrowLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 11, weight: .medium))
            configuration.title
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(Theme.Palette.danger)
    }
}
