import AppKit
import SwiftUI

/// Explains the macOS folder prompts a scan triggers (Downloads, Desktop, Documents) and offers
/// Full Disk Access instead. Hidden once access is granted.
struct CleanupAccessNotice: View {
    @State private var hasFullDiskAccess = FullDiskAccess.isGranted

    var body: some View {
        if !hasFullDiskAccess {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.Palette.warning)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Grant Full Disk Access for a complete scan")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text("Without it, macOS asks before App Updater can look in Downloads, Desktop and Documents.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Open Privacy Settings…", action: FullDiskAccess.openSettings)
                    .buttonStyle(.secondary)
                    .fixedSize()
            }
            .padding(.horizontal, CleanupTableMetrics.rowInset)
            .padding(.vertical, Theme.Spacing.m)
            .background(shape.fill(Theme.Palette.warning.opacity(0.06)))
            .overlay(shape.strokeBorder(Theme.Palette.warning.opacity(0.22), lineWidth: 0.5))
            // The user may grant access in System Settings and come back.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                hasFullDiskAccess = FullDiskAccess.isGranted
            }
        }
    }
}

/// Full Disk Access detection: the per-user TCC database is only readable with it.
enum FullDiskAccess {
    static var isGranted: Bool {
        let tcc = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/com.apple.TCC/TCC.db")
        return FileManager.default.isReadableFile(atPath: tcc.path)
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(url)
    }
}
