import AppUpdaterCore
import SwiftUI

/// Inspector "Updates" (`.mg`): beta channel, version ceiling, ignore and revert, one row each.
struct AppUpdateSettings: View {
    let app: InstalledApp
    let viewModel: UpdatesViewModel
    let onRevert: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppInspectorSectionHead(title: String(localized: "Updates"))
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                    settingRow(row)
                        .overlay(alignment: .top) {
                            if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
                        }
                }
            }
            .padding(.bottom, 6)
        }
    }

    private enum Row: Hashable {
        case beta, ceiling, ignore, revert
    }

    private var rows: [Row] {
        var rows: [Row] = []
        if app.sparkleFeedURL != nil, !app.isFromAppStore { rows.append(.beta) }
        if !app.isFromAppStore { rows.append(.ceiling) }
        rows.append(.ignore)
        if viewModel.backup(for: app) != nil { rows.append(.revert) }
        return rows
    }

    @ViewBuilder
    private func settingRow(_ row: Row) -> some View {
        switch row {
        case .beta: betaRow
        case .ceiling: ceilingRow
        case .ignore: ignoreRow
        case .revert: revertRow
        }
    }

    // MARK: Rows

    @ViewBuilder
    private var betaRow: some View {
        let title = String(localized: "Include beta versions")
        if viewModel.managedGate.areBetaChannelsAllowed {
            line(title, String(localized: "Uses \(app.name)'s Sparkle beta channel")) {
                Toggle(title, isOn: Binding(
                    get: { viewModel.isBetaOptedIn(app) },
                    set: { viewModel.setBeta($0, for: app) }
                ))
                .toggleStyle(AppSwitchStyle())
                .labelsHidden()
            }
        } else {
            line(title, String(localized: "Turned off by your organization")) { locked(String(localized: "Managed")) }
        }
    }

    private var ceilingRow: some View {
        let ceiling = viewModel.exclusions.ceiling(for: app.bundleIdentifier)
        let options = VersionCeilingOptions(version: app.shortVersion)
        let subtitle = ceiling.map { String(localized: "Updates stop at \($0).x") }
            ?? String(localized: "Hold it at a major or minor")
        return line(String(localized: "Stay on version"), subtitle) {
            Menu {
                Button("Any Version") { viewModel.setCeiling(nil, for: app) }
                Divider()
                Button("Stay on \(options.major).x") { viewModel.setCeiling(options.major, for: app) }
                if let minor = options.minor {
                    Button("Stay on \(minor).x") { viewModel.setCeiling(minor, for: app) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(ceiling.map { "\($0).x" } ?? String(localized: "Any version"))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.Palette.textTertiary)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.secondary)
            .menuIndicator(.hidden)
            .controlSize(.small)
            .fixedSize()
            .help("Keep this app on its current major or minor version")
        }
    }

    @ViewBuilder
    private var ignoreRow: some View {
        let title = String(localized: "Ignore updates")
        if viewModel.isIgnoreLocked(app.bundleIdentifier) {
            line(title, String(localized: "A configuration profile excludes this app")) { locked(String(localized: "Ignored")) }
        } else {
            line(title, String(localized: "Skip it in checks and Update All")) {
                Toggle(title, isOn: Binding(
                    get: { viewModel.exclusions.isIgnored(app.bundleIdentifier) },
                    set: { $0 ? viewModel.ignore(app) : viewModel.include(app.bundleIdentifier) }
                ))
                .toggleStyle(AppSwitchStyle())
                .labelsHidden()
            }
        }
    }

    @ViewBuilder
    private var revertRow: some View {
        if let backup = viewModel.backup(for: app) {
            line(
                String(localized: "Revert to \(backup.version)"),
                String(localized: "Backed up \(backup.createdAt.formatted(.relative(presentation: .named))), before the last update")
            ) {
                Button(action: onRevert) {
                    Label("Revert…", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.secondary)
                .controlSize(.small)
            }
        }
    }

    // MARK: Building blocks

    private func line(_ title: String, _ subtitle: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.Palette.textPrimary)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
        .padding(.vertical, 6)
        .frame(minHeight: 42)
    }

    private func locked(_ title: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "lock").font(.system(size: 10, weight: .medium))
            Text(title)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(Theme.Palette.textTertiary)
    }
}
