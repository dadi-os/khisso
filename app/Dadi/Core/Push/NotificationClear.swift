import Foundation
import UserNotifications
import os

/// Takes an agent's delivered notifications off the lock screen and Notification Centre once their thread is read.
enum NotificationClear {
    private static let log = Logger(subsystem: "com.dadi.khisso", category: "push")

    /// A delivered notification as the rule reads it.
    struct Delivered: Equatable, Sendable {
        let identifier: String
        let payload: PushPayload?
    }

    /// The identifiers of the delivered notifications of `agentId`'s thread whose message seq is at most `readSeq`. One whose
    /// payload says nothing of its seq is left where it is.
    static func identifiers(in delivered: [Delivered], agentId: String, readSeq: Int) -> [String] {
        delivered.compactMap { item in
            guard case .message(let agent, let seq)? = item.payload, agent == agentId, seq <= readSeq else { return nil }
            return item.identifier
        }
    }

    /// Removes the delivered notifications of `agentId`'s thread through `readSeq`.
    static func remove(agentId: String, through readSeq: Int, center: UNUserNotificationCenter = .current()) async {
        let delivered = await center.deliveredNotifications().map {
            Delivered(identifier: $0.request.identifier, payload: PushPayload(userInfo: $0.request.content.userInfo))
        }
        let identifiers = identifiers(in: delivered, agentId: agentId, readSeq: readSeq)
        if !identifiers.isEmpty { center.removeDeliveredNotifications(withIdentifiers: identifiers) }
        log.info("code=push_cleared agent=\(agentId, privacy: .public) through=\(readSeq) delivered=\(delivered.count) removed=\(identifiers.count)")
    }
}
