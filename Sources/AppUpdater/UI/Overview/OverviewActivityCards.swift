import AppUpdaterCore
import MaintenanceCore
import SwiftUI

// MARK: - Recently updated

/// Timeline of the last installed updates: icon, name, version change (changed part bold) and when.
struct OverviewRecentCard: View {
    let viewModel: UpdatesViewModel
    let onNavigate: (SidebarItem) -> Void
    let onSelect: (UpdateHistoryEntry) -> Void

    private static let limit = 4

    var body: some View {
        let entries = Array(viewModel.history.filter { $0.outcome == .succeeded }.prefix(Self.limit))
        VStack(alignment: .leading, spacing: 0) {
            OverviewSectionHeader(title: String(localized: "Recently updated")) {
                OverviewLink(title: String(localized: "History")) { onNavigate(.history) }
            }
            VStack(spacing: 0) {
                if entries.isEmpty {
                    Text("Updates you install show up here.")
                        .font(.system(size: 12))
                        .foregroundStyle(OverviewStyle.label3)
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    OverviewTimelineRow(
                        entry: entry, icon: icon(for: entry), isFirst: index == 0, isLast: index == entries.count - 1
                    ) { onSelect(entry) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overviewCard()
        }
    }

    private func icon(for entry: UpdateHistoryEntry) -> NSImage? {
        viewModel.installedApps.first { $0.bundleIdentifier == entry.bundleID }.map(viewModel.icon(for:))
    }
}

private struct OverviewTimelineRow: View {
    let entry: UpdateHistoryEntry
    let icon: NSImage?
    let isFirst: Bool
    let isLast: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon { OverviewAppIcon(image: icon, size: 28) } else { OverviewGlyph(symbol: "app", size: 28) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.appName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    versions
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(OverviewFormat.day(entry.date))
                    .font(.system(size: 12))
                    .foregroundStyle(OverviewStyle.label3)
                    .lineLimit(1)
            }
            .padding(.leading, 34)
            .padding(.trailing, 16)
            .frame(height: 50)
            .background(alignment: .leading) { rail }
            .background(isHovered ? OverviewStyle.hover : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var versions: some View {
        HStack(spacing: 4) {
            Text(entry.fromVersion).foregroundStyle(Theme.Palette.textSecondary)
            Text(verbatim: "→").foregroundStyle(OverviewStyle.label3)
            VersionDiffText(old: entry.fromVersion, new: entry.toVersion)
        }
        .font(.system(size: 11.5).monospacedDigit())
    }

    /// Vertical line through the dots; the newest dot is filled.
    private var rail: some View {
        VStack(spacing: 0) {
            Rectangle().fill(isFirst ? .clear : OverviewStyle.separatorStrong).frame(width: 1)
            Circle()
                .fill(isFirst ? Theme.Palette.textSecondary : OverviewStyle.card)
                .overlay(Circle().strokeBorder(isFirst ? .clear : OverviewStyle.label3, lineWidth: 1.5))
                .frame(width: 7, height: 7)
            Rectangle().fill(isLast ? .clear : OverviewStyle.separatorStrong).frame(width: 1)
        }
        .frame(width: 7)
        .frame(maxHeight: .infinity)
        .padding(.leading, 13)
    }
}

// MARK: - Startup

/// Login items at a glance: how many, flags for unsigned / missing ones, and the items worth a look.
struct OverviewStartupCard: View {
    let model: StartupModel
    let onNavigate: (SidebarItem) -> Void

    private static let limit = 3

    var body: some View {
        let items = model.visibleItems
        VStack(alignment: .leading, spacing: 0) {
            OverviewSectionHeader(title: String(localized: "Startup")) {
                OverviewLink(title: String(localized: "Startup Items")) { onNavigate(.startup) }
            }
            VStack(spacing: 0) {
                summary(items)
                Rectangle().fill(OverviewStyle.separator).frame(height: 0.5)
                ForEach(Array(featured(items).enumerated()), id: \.element.id) { index, item in
                    OverviewStartupRow(item: item, icon: model.icon(for: item), model: model, showsSeparator: index > 0)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .overviewCard()
        }
    }

    private func summary(_ items: [StartupItem]) -> some View {
        let unsigned = items.count(where: \.isUnsigned)
        let missing = items.count { $0.signature == nil }
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            if model.state == .loading && items.isEmpty {
                Text("Reading startup items…").font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
            } else {
                Text(verbatim: "\(items.count(where: \.isEnabled))")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text("items open at login").font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer(minLength: 0)
            if unsigned > 0 { flag(String(localized: "\(unsigned) unsigned"), tint: Theme.Palette.warning) }
            if missing > 0 { flag(String(localized: "\(missing) missing"), tint: Theme.Palette.textSecondary) }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func flag(_ title: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(title)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(Capsule().fill(OverviewStyle.sunken))
        .fixedSize()
    }

    /// Items with an app first, then unsigned and missing ones: what the user recognises and what needs a look.
    private func featured(_ items: [StartupItem]) -> [StartupItem] {
        let flagged = items.filter { $0.isUnsigned || $0.signature == nil }
        let known = items.filter { $0.appBundleURL != nil && !flagged.contains($0) && $0.isEnabled }
        let picked = Array(known.prefix(max(1, Self.limit - flagged.count))) + flagged
        return Array(picked.prefix(Self.limit))
    }
}

private struct OverviewStartupRow: View {
    let item: StartupItem
    let icon: NSImage?
    let model: StartupModel
    let showsSeparator: Bool

    private var isMissing: Bool { item.signature == nil }
    private var isPlainName: Bool { item.appName != nil && !item.isUnsigned && !isMissing }

    var body: some View {
        HStack(spacing: 10) {
            if let icon, isPlainName { OverviewAppIcon(image: icon, size: 24) } else { OverviewGlyph(symbol: "cube", size: 24) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(isPlainName ? .system(size: 13, weight: .medium) : .system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(item.isUnsigned ? Theme.Palette.warning : Theme.Palette.textSecondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle().fill(OverviewStyle.separator).frame(height: 0.5).padding(.leading, 50)
            }
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if isMissing {
            Button(String(localized: "Show")) { model.revealInFinder(item) }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .help(String(localized: "Show the startup item’s file in Finder"))
        } else {
            OverviewToggle(isOn: item.isEnabled, isLocked: !item.isControllable || model.isPending(item)) { enabled in
                Task { await model.setEnabled(enabled, for: item) }
            }
        }
    }

    private var title: String {
        if isPlainName { return item.displayName }
        return item.executableURL?.lastPathComponent ?? item.label.split(separator: ".").last.map(String.init) ?? item.label
    }

    private var subtitle: String {
        let signer = Self.signer(item.signature?.signerName)
        let owner = isPlainName ? (signer ?? item.appName) : (item.appName ?? signer)
        let reason: String
        if item.isUnsigned {
            reason = String(localized: "Not signed by a known developer")
        } else if isMissing {
            reason = String(localized: "Its program is missing")
        } else {
            reason = item.kind.title
        }
        return [reason, owner].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Developer ID Application: Raycast Technologies (TEAM)" → "Raycast Technologies".
    private static func signer(_ name: String?) -> String? {
        guard let name else { return nil }
        let afterColon = name.split(separator: ":", maxSplits: 1).last.map(String.init) ?? name
        let trimmed = afterColon.split(separator: "(").first.map(String.init) ?? afterColon
        return trimmed.trimmingCharacters(in: .whitespaces)
    }
}
