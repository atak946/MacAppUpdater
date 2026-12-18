import Foundation
import os
import UserNotifications

protocol CleanupNotifying: Sendable {
    func notifyCleaned(bytes: Int64) async
    func notifyReclaimable(bytes: Int64) async
    func notifyLowDiskSpace(freeBytes: Int64, volumeName: String) async
}

/// Local notifications of the scheduled cleanup and the low-disk alert. Clicking one opens the
/// Cleanup page (see `NotificationClickRouter`). Authorization is requested at launch by `UpdateNotifier`.
struct CleanupNotifier: CleanupNotifying {
    /// `userInfo` key naming the main-window page a click should open.
    static let pageKey = "page"
    static let cleanupPage = "cleanup"
    /// Identifier prefix of every notification posted here.
    static let identifierPrefix = "com.macappupdater.cleanup."

    private static let logger = Logger(subsystem: "com.macappupdater", category: "CleanupNotifier")

    /// UNUserNotificationCenter raises an exception outside of an app bundle (e.g. `swift run`).
    static var isAvailable: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    func notifyCleaned(bytes: Int64) async {
        await post(
            id: "scheduled",
            title: String(localized: "Cleaned \(Self.format(bytes))"),
            body: String(localized: "Caches and other safe items were moved to the Trash.")
        )
    }

    func notifyReclaimable(bytes: Int64) async {
        await post(
            id: "scheduled",
            title: String(localized: "\(Self.format(bytes)) can be cleaned up"),
            body: String(localized: "Open Cleanup to review what can be removed.")
        )
    }

    func notifyLowDiskSpace(freeBytes: Int64, volumeName: String) async {
        await post(
            id: "low-disk",
            title: String(localized: "Your disk is almost full"),
            body: String(localized: "Only \(Self.format(freeBytes)) free on \(volumeName). Open Cleanup to free space.")
        )
    }

    static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Same `id` replaces the previous notification of that kind.
    private func post(id: String, title: String, body: String) async {
        guard Self.isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = [Self.pageKey: Self.cleanupPage]
        let request = UNNotificationRequest(identifier: Self.identifierPrefix + id, content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            Self.logger.error("Failed to post cleanup notification: \(error.localizedDescription, privacy: .public)")
        }
    }
}
