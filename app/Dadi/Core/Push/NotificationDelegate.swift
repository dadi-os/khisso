import Foundation
import UserNotifications
import os

/// The app's side of the notification centre. While the app is in front an agent's message is not shown (the Agents badge
/// and the list already show it), nor a routing failure (the composer says it); the rest are shown as banners. A tap opens
/// what it is about, and Reply sends. The category that offers Reply is registered here.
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
        let options = Self.presentation(of: PushPayload(userInfo: notification.request.content.userInfo))
        if options.isEmpty { Self.log.info("code=push_not_presented in the foreground") }
        return options
    }

    /// How a notification is shown while the app is in front; a notification with no payload is this phone's own notice.
    nonisolated static func presentation(of payload: PushPayload?) -> UNNotificationPresentationOptions {
        switch payload {
        case .message, .clear, .notice(_, .routeFailed, _): []
        case .notice, nil: [.banner, .list]
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let answered = NotificationResponse(response)
        await push.handle(answered)
    }
}
