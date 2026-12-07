import Foundation
import UserNotifications
import os

/// Rewrites the placeholder of a dadi alert push into the message. The push carries only the agent and the message's seq, so
/// no words pass through Apple; this reads the message from Hath over the device VPN and sets the agent's name as the title and
/// the message's preview as the body. When it cannot, the placeholder stands and the reason is logged under a stable code.
final class NotificationService: UNNotificationServiceExtension, @unchecked Sendable {
    private static let log = Logger(subsystem: "com.dadi.khisso.notify", category: "notify")

    /// The content and its handler, until delivered; the system's types are not Sendable, and only this class touches them.
    private final class Pending: @unchecked Sendable {
        let content: UNMutableNotificationContent
        let deliver: (UNNotificationContent) -> Void

        init(content: UNMutableNotificationContent, deliver: @escaping (UNNotificationContent) -> Void) {
            self.content = content
            self.deliver = deliver
        }
    }

    private let state = OSAllocatedUnfairLock<Pending?>(initialState: nil)
    private var task: Task<Void, Never>?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        let content = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        guard case .message(let agentId, let seq)? = PushPayload(userInfo: request.content.userInfo) else {
            Self.log.error("code=notify_payload_unreadable")
            return contentHandler(content)
        }
        content.threadIdentifier = agentId
        content.categoryIdentifier = PushCategory.message
        let pending = Pending(content: content, deliver: contentHandler)
        state.withLock { $0 = pending }
        task = Task {
            let fetch = NotificationFetch(session: URLSession(configuration: .ephemeral))
            do {
                let message = try await fetch.content(agentId: agentId, seq: seq)
                pending.content.title = message.title
                pending.content.body = message.body
            } catch {
                Self.log.error("code=\((error as? NotificationFetch.Failure)?.code ?? "notify_failed", privacy: .public) agent=\(agentId, privacy: .public) seq=\(seq)")
            }
            finish()
        }
    }

    override func serviceExtensionTimeWillExpire() {
        task?.cancel()
        Self.log.error("code=notify_time_expired")
        finish()
    }

    /// Delivers the content once, whichever of the fetch and the deadline comes first.
    private func finish() {
        guard let pending = state.withLock({ current in defer { current = nil }; return current }) else { return }
        pending.deliver(pending.content)
    }
}
