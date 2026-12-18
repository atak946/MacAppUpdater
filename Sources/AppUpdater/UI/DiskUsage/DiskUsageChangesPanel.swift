import Foundation
import MaintenanceCore
import SwiftUI

/// "Changes since <date>" in the chart column: what grew and shrank since an earlier scan of the
/// same folder. Each row shows that entry in the table when clicked.
struct DiskUsageChangesPanel: View {
    let changes: DiskUsageModel.Changes
    let onShow: (String) -> Void

    var body: some View {
        switch changes {
        case .pending:
            EmptyView()
        case .noBaseline:
            section(title: String(localized: "Changes")) {
                note(String(localized: "Scan again later to see what changed."))
            }
        case .loaded(let changes):
            section(title: String(localized: "Changes since \(changes.since.formatted(date: .abbreviated, time: .shortened))")) {
                if changes.isEmpty {
                    note(String(localized: "Nothing grew or shrank by more than 100 MB."))
                } else {
                    rows(changes)
                }
            }
        }
    }

    private func section(title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Theme.Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func rows(_ changes: DiskUsageChanges) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(changes.grown) { DiskUsageChangeRow(change: $0, onShow: onShow) }
            if !changes.grown.isEmpty, !changes.shrunk.isEmpty {
                Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5).padding(.vertical, 4)
            }
            ForEach(changes.shrunk) { DiskUsageChangeRow(change: $0, onShow: onShow) }
        }
    }
}

/// "+8.2 GB  ~/Library/Developer", clickable, with a hover fill.
private struct DiskUsageChangeRow: View {
    let change: DiskUsageChange
    let onShow: (String) -> Void

    @State private var isHovered = false

    var body: some View {
        Button { onShow(change.path) } label: {
            HStack(spacing: 10) {
                Text(verbatim: Self.signedBytes(change.deltaBytes))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(change.deltaBytes > 0 ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                    .frame(width: 72, alignment: .trailing)
                Text(verbatim: (change.path as NSString).abbreviatingWithTildeInPath)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isHovered ? Theme.Palette.hairline : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(change.path)
        .accessibilityLabel(Text(accessibilityText))
    }

    private var accessibilityText: String {
        let name = (change.path as NSString).lastPathComponent
        let amount = DiskUsageStyle.bytes(abs(change.deltaBytes))
        return change.deltaBytes > 0
            ? String(localized: "\(name) grew by \(amount)")
            : String(localized: "\(name) shrank by \(amount)")
    }

    /// "+8.2 GB" / "−1.4 GB".
    static func signedBytes(_ delta: Int64) -> String {
        let amount = DiskUsageStyle.bytes(abs(delta))
        return delta > 0 ? "+\(amount)" : "\u{2212}\(amount)"
    }
}
