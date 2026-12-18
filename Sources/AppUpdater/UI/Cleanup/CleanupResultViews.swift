import AppKit
import MaintenanceCore
import SwiftUI

/// Done state: what was freed, where it went, and what couldn't be removed.
struct CleanupDoneView: View {
    let result: CleanupResult
    var icon: (CleanupItem) -> NSImage? = { _ in nil }
    let onRescan: () -> Void
    let onDone: () -> Void
    /// "Undo": puts back everything this clean moved to the Trash. Hidden when nil.
    var onPutBack: (() -> Void)?

    @State private var volume = VolumeCapacity.startupVolume()
    @State private var isPuttingBack = false

    private var canPutBack: Bool { onPutBack != nil && !result.trashedLocations.isEmpty }

    private var moved: Int64 { result.removed.filter { !$0.category.isPermanent }.reduce(0) { $0 + $1.sizeInBytes } }
    private var deleted: Int64 { result.removed.filter { $0.category.isPermanent }.reduce(0) { $0 + $1.sizeInBytes } }
    private var leftInPlace: Int64 { result.failed.reduce(0) { $0 + $1.item.sizeInBytes } }

    var body: some View {
        GeometryReader { proxy in
        ScrollView {
            CleanupCenterState(
                symbol: "checkmark.circle", tint: Theme.Palette.success,
                title: String(localized: "Freed \(CleanupFormat.bytes(result.reclaimedBytes))"), isLarge: true,
                message: message
            ) {
                stats.padding(.top, 22)
                if !result.failed.isEmpty { failures.padding(.top, 18) }
                HStack(spacing: 8) {
                    if canPutBack { undoButton }
                    Button("Rescan", action: onRescan).buttonStyle(.secondary)
                    Button(action: onDone) {
                        HStack(spacing: 6) {
                            Text("Done")
                            ToolbarKeyCap(keys: "↩", isOnAccent: true)
                        }
                    }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
                }
                .padding(.top, 18)
            }
            // Centred like the demo while it fits; scrolls when the failure list is long.
            .frame(minHeight: proxy.size.height)
        }
        }
    }

    private var undoButton: some View {
        Button {
            isPuttingBack = true
            onPutBack?()
        } label: {
            Label("Undo", systemImage: "arrow.uturn.backward").labelStyle(.titleAndIcon)
        }
        .buttonStyle(.secondary)
        .disabled(isPuttingBack)
        .keyboardShortcut("z", modifiers: .command)
        .help("Put back everything this cleanup moved to the Trash (⌘Z)")
    }

    private var message: String {
        let removed = result.removed.count
        guard !result.failed.isEmpty else {
            return String(localized: "\(removed) items moved to the Trash. Empty the Trash to reclaim the space for good.")
        }
        return String(localized: "\(removed) items moved to the Trash, \(result.failed.count) couldn't be removed. Empty the Trash to reclaim the space for good.")
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat(String(localized: "Moved to the Trash"), moved, String(localized: "Restorable until emptied"))
            Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5)
            stat(String(localized: "Deleted permanently"), deleted, String(localized: "Was already in the Trash"))
            Rectangle().fill(Theme.Palette.hairline).frame(width: 0.5)
            if let volume {
                stat(String(localized: "Free after emptying"), volume.availableBytes + moved,
                     String(localized: "Now \(CleanupFormat.bytes(volume.availableBytes)) free"))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 560)
        .demoCard()
    }

    private func stat(_ label: String, _ bytes: Int64, _ note: String) -> some View {
        let parts = CleanupFormat.bytes(bytes).split(separator: " ", maxSplits: 1).map(String.init)
        return VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textSecondary)
            (Text(parts.first ?? "").font(.system(size: 17, weight: .semibold))
                + Text(verbatim: " " + (parts.dropFirst().first ?? "")).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Palette.textSecondary))
                .padding(.vertical, 1)
            Text(note).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var failures: some View {
        VStack(alignment: .leading, spacing: 0) {
            CleanupMinorHeader(
                title: String(localized: "Not removed"), count: result.failed.count,
                meta: String(localized: "\(CleanupFormat.bytes(leftInPlace)) left in place")
            )
            .padding(.horizontal, 4)
            VStack(spacing: 0) {
                ForEach(Array(result.failed.enumerated()), id: \.element.item.id) { index, failure in
                    CleanupFailureRow(failure: failure, icon: icon(failure.item)).overlay(alignment: .top) {
                        if index > 0 { DemoRowSeparator(leading: 58) }
                    }
                }
            }
            .demoCard()
        }
        .frame(width: 560)
    }
}

/// `.frow` on the result screen: an item that stayed, with the reason.
private struct CleanupFailureRow: View {
    let failure: CleanupFailure
    let icon: NSImage?
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(nsImage: icon).resizable().interpolation(.high).frame(width: 32, height: 32)
            } else {
                CleanupGlyph(category: failure.item.category)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(failure.item.displayName).font(.system(size: 13, weight: .medium))
                Text(failure.reason).font(.system(size: 11.5)).foregroundStyle(Theme.Palette.warning)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { NSWorkspace.shared.activateFileViewerSelecting([failure.item.url]) } label: {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(IconButtonStyle())
            .help("Show in Finder")
            .opacity(isHovered && failure.item.url.isFileURL ? 1 : 0)
            .disabled(!failure.item.url.isFileURL)
            Text(CleanupFormat.bytes(failure.item.sizeInBytes))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
        .background(isHovered ? Theme.Palette.hoverFill : Color.clear)
        .onHover { isHovered = $0 }
    }
}

/// Nothing found.
struct CleanupEmptyView: View {
    let onRescan: () -> Void

    var body: some View {
        CleanupCenterState(
            symbol: "checkmark.circle", tint: Theme.Palette.success, title: String(localized: "Nothing to clean up"),
            message: String(localized: "Your Mac has no caches, logs or leftovers worth removing right now. App Updater looked through \(CleanupCategory.allCases.count) categories.")
        ) {
            Button(action: onRescan) { Label("Rescan", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon) }
                .buttonStyle(.secondary)
                .padding(.top, 18)
        }
    }
}

/// The scan failed.
struct CleanupErrorView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        CleanupCenterState(
            symbol: "exclamationmark.triangle", tint: Theme.Palette.warning,
            title: String(localized: "Couldn't finish the scan"),
            message: message + " " + String(localized: "Granting Full Disk Access usually fixes this.")
        ) {
            HStack(spacing: 8) {
                Button("Open Privacy Settings…", action: FullDiskAccess.openSettings).buttonStyle(.secondary)
                Button("Try Again", action: onRetry).buttonStyle(.primary)
            }
            .padding(.top, 18)
        }
    }
}

/// `.center-state`: big icon, title, message and actions, centred in the page.
struct CleanupCenterState<Extra: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    var isLarge = false
    let message: String
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: symbol).font(.system(size: 38, weight: .light)).foregroundStyle(tint).padding(.bottom, 14)
            Text(title).font(.system(size: isLarge ? 28 : 20, weight: .semibold)).tracking(isLarge ? -0.56 : -0.4)
            Text(message)
                .font(.system(size: 13.5))
                .lineSpacing(3)
                .foregroundStyle(Theme.Palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            extra
        }
        .padding(.top, 40)
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
