import Foundation
import UserNotifications
import os

/// The app's side of the notification centre: a notification is never shown while the app is in front (the Agents badge and
/// the Now grid already show it), a tap opens the thread, and Reply sends. The category that offers Reply is registered here.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private static let log = Logger(subsystem: "com.dadi.khisso", category: "push")
    private let push: Push

    /// - Parameter push: what answers a tap or a Reply.
    @MainActor
    init(push: Push) {
        self.push = push
        super.init()
    }

    /// The category the extension puts on a message's notification: Reply, with a text field.
    static var category: UNNotificationCategory {
        let reply = UNTextInputNotificationAction(identifier: PushCategory.reply, title: "Reply", options: [], textInputButtonTitle: "Send", textInputPlaceholder: "Reply")
        return UNNotificationCategory(identifier: PushCategory.message, actions: [reply], intentIdentifiers: [], options: [])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        Self.log.info("code=push_not_presented in the foreground")
        return []
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let answered = NotificationResponse(response)
        await push.handle(answered)
    }
}
