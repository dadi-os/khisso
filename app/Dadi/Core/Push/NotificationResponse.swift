import Foundation
import UserNotifications

/// What a delivered notification was answered with, as plain values: the notification's identifier and payload, the action
/// chosen and the text typed into a Reply.
struct NotificationResponse: Equatable, Sendable {
    let identifier: String
    let payload: PushPayload?
    /// `UNNotificationDefaultActionIdentifier` for a tap, or the action's identifier.
    let action: String
    let text: String?

}

extension NotificationResponse {
    /// The response the notification centre delivered.
    init(_ response: UNNotificationResponse) {
        self.init(identifier: response.notification.request.identifier, payload: PushPayload(userInfo: response.notification.request.content.userInfo), action: response.actionIdentifier, text: (response as? UNTextInputNotificationResponse)?.userText)
    }
}
