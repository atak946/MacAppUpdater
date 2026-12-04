import AppKit
import MaintenanceCore
import SwiftUI

/// "App permissions": the privacy permissions grouped by service, a Full Disk Access request when the
/// database can't be read, or an empty state.
struct SecurityPermissionsSection: View {
    let model: SecurityModel
    let content: SecurityPageContent
    @Binding var filter: SecurityPermissionFilter
    let selection: SecuritySelection?
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoSectionHead(
                title: String(localized: "App permissions"),
                count: model.hidesPermissionList ? nil : model.allPermissions.count
            ) {
                if !model.hidesPermissionList { filterControl }
            }
            Text("Apps you allowed to use your camera, microphone, screen, files or keystrokes. Anything you don't recognize or no longer use can be switched off in Privacy & Security.")
                .font(.system(size: 12))
                .lineSpacing(2)
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(maxWidth: 560, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            if model.needsFullDiskAccess {
                SecurityFullDiskAccessCard(model: model)
            } else if model.isPermissionListUnavailable {
                SecurityPermissionsUnavailableCard(model: model)
            } else {
                list
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private var filterControl: some View {
        DemoSegmented(
            items: [
                .init(option: .all, title: String(localized: "All"), count: model.allPermissions.count),
                .init(
                    option: .flagged, title: String(localized: "Flagged"), count: model.flaggedCount,
                    countTint: model.flaggedCount > 0 ? Theme.Palette.warning : nil
                ),
            ],
            selection: $filter
        )
    }

    @ViewBuilder
    private var list: some View {
        let groups = content.permissionGroups
        if groups.isEmpty {
            emptyState.demoCard()
        } else {
            VStack(spacing: 0) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    if index > 0 { Rectangle().fill(Theme.Palette.hairlineStrong).frame(height: 0.5) }
                    groupView(group)
                }
            }
            .demoCard()
        }
    }

    private var emptyState: some View {
        let isSearching = !content.search.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(spacing: 4) {
            Image(systemName: isSearching ? "magnifyingglass" : "checkmark.circle")
                .font(.system(size: 18))
                .foregroundStyle(Theme.Palette.textTertiary)
            Text(emptyMessage(isSearching: isSearching))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 16)
    }

    private func emptyMessage(isSearching: Bool) -> String {
        if isSearching { return String(localized: "No apps match “\(content.search)”.") }
        if filter == .flagged { return String(localized: "No flagged permissions. Every app with access is installed and in use.") }
        return String(localized: "No apps have asked for these permissions.")
    }

    private func groupView(_ group: SecurityModel.PermissionGroup) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: group.service.glyph)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .frame(width: 16)
                (Text(group.service.title).fontWeight(.semibold)
                    + Text(verbatim: "  \(group.entries.count)").fontWeight(.medium).foregroundStyle(Theme.Palette.textTertiary))
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                DemoLinkButton(title: String(localized: "Open in Privacy & Security"), isExternal: true) {
                    model.openSettings(group.service.settingsURL)
                }
            }
            .padding(.leading, 20)
            .padding(.trailing, 12)
            .frame(height: 34)
            .background(Theme.Palette.sunken)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
            ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                SecurityPermissionRow(
                    entry: entry, model: model, isSelected: selection == .app(entry.client),
                    showsSeparator: index > 0 && !isNeighbourOfSelection(group.entries, index),
                    onSelect: { onSelect(entry.client) }
                )
                .id(SecuritySelection.app(entry.client))
            }
        }
    }

    private func isNeighbourOfSelection(_ entries: [PermissionEntry], _ index: Int) -> Bool {
        [entries[index].client, entries[index - 1].client].contains { selection == .app($0) }
    }
}

/// `.prow`: one app holding one permission.
private struct SecurityPermissionRow: View {
    let entry: PermissionEntry
    let model: SecurityModel
    let isSelected: Bool
    let showsSeparator: Bool
    let onSelect: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: model.icon(for: entry))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
                .opacity(entry.flags.contains(.notInstalled) ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(entry.appName).font(.system(size: 13, weight: .medium))
                    if let flag = entry.flags.sorted(by: { $0.title < $1.title }).first {
                        SecurityFlagPill(title: flag.title).help(flag.reason)
                    }
                }
                Text(SecurityPermissionCopy.subtitle(for: entry))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            actions.opacity(isHovered || isSelected ? 1 : 0)
            SecurityAllowState(isAllowed: entry.isAllowed).frame(width: 74, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(isSelected ? Theme.Palette.selectionFill : isHovered ? Theme.Palette.hoverFill : .clear)
        .overlay(alignment: .top) {
            if showsSeparator && !isHovered && !isSelected { DemoRowSeparator(leading: 54) }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onSelect)
    }

    private var actions: some View {
        HStack(spacing: 2) {
            if let url = entry.appURL {
                Button { SecurityModel.revealInFinder(url) } label: { Image(systemName: "arrow.up.forward.app") }
                    .buttonStyle(IconButtonStyle())
                    .help("Show in Finder")
            }
            Button("Remove Access…") { model.openSettings(entry.service.settingsURL) }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .help("Opens the \(entry.service.title) list in Privacy & Security, where you can switch the app off.")
        }
    }
}

/// `.allow`: "✓ Allowed" or "✕ Denied".
struct SecurityAllowState: View {
    let isAllowed: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: isAllowed ? "checkmark" : "xmark").font(.system(size: 9.5, weight: .bold))
            Text(isAllowed ? LocalizedStringKey("Allowed") : LocalizedStringKey("Denied"))
        }
        .font(.system(size: 12))
        .foregroundStyle(isAllowed ? Theme.Palette.textSecondary : Theme.Palette.textTertiary)
        .fixedSize()
    }
}

/// `.pill`: amber flag next to an app name.
struct SecurityFlagPill: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Theme.Palette.warning)
            .padding(.horizontal, 6)
            .frame(height: 16)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.Palette.warning.opacity(0.13)))
            .fixedSize()
    }
}

/// Text shared by permission rows and the app inspector.
enum SecurityPermissionCopy {
    /// "Last opened today", or the identifier of an app that is gone.
    static func subtitle(for entry: PermissionEntry) -> String {
        if entry.flags.contains(.notInstalled) || entry.appURL == nil { return entry.client }
        guard let lastUsed = entry.lastUsed else { return String(localized: "Never opened") }
        return String(localized: "Last opened \(relativeDay(lastUsed))")
    }

    static func relativeDay(_ date: Date) -> String { RelativeDay.text(date) }
}
