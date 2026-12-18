import AppKit
import Observation
import UserNotifications

/// Asks the main window to show a page from outside the view tree (e.g. a notification click).
/// `MainWindowView` observes `requestedPage`, switches to it and clears it.
@MainActor
@Observable
final class MainWindowRouter {
    static let shared = MainWindowRouter()

    var requestedPage: SidebarItem?

    /// Brings the main window forward and requests `page`; a window built later picks it up on appear.
    func show(_ page: SidebarItem) {
        requestedPage = page
        NSApp.activate()
        NSApp.windows.first { $0.identifier?.rawValue == "main" }?.makeKeyAndOrderFront(nil)
    }
}

/// `UNUserNotificationCenter` delegate: a click on a cleanup notification opens the Cleanup page.
/// Other notifications keep the system's default handling (activate the app, not shown in front).
final class NotificationClickRouter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let page = response.notification.request.content.userInfo[CleanupNotifier.pageKey] as? String
        let isDefaultAction = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        if isDefaultAction, page == CleanupNotifier.cleanupPage {
            Task { @MainActor in MainWindowRouter.shared.show(.cleanup) }
        }
        completionHandler()
    }

    /// Cleanup alerts also show while the app is frontmost; others stay as before (not presented).
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isCleanup = notification.request.identifier.hasPrefix(CleanupNotifier.identifierPrefix)
        completionHandler(isCleanup ? [.banner, .list, .sound] : [])
    }
}
