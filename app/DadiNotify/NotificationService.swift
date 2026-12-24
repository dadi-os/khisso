import Foundation
import UserNotifications
import os

/// Rewrites the placeholder of a dadi alert push into its words. The push carries only ids, so no words pass through Apple;
/// this reads the message or notification from Hath over the device VPN and sets its title and body (for a
/// message, the agent's name and the message's preview). When it cannot, the placeholder stands and the reason is logged under a stable code.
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
        let read: @Sendable (NotificationFetch) async throws -> NotificationFetch.Content
        let about: String
        switch PushPayload(userInfo: request.content.userInfo) {
        case .message(let agentId, let seq):
            content.threadIdentifier = agentId
            content.categoryIdentifier = PushCategory.message
            read = { try await $0.content(agentId: agentId, seq: seq) }
            about = "agent=\(agentId) seq=\(seq)"
        case .notice(let id, _, _):
            read = { try await $0.content(notificationId: id) }
            about = "notification=\(id)"
        case .clear, nil:
            Self.log.error("code=notify_payload_unreadable")
            return contentHandler(content)
        }
        let pending = Pending(content: content, deliver: contentHandler)
        state.withLock { $0 = pending }
        task = Task {
            let fetch = NotificationFetch(session: URLSession(configuration: .ephemeral))
            do {
                let found = try await read(fetch)
                pending.content.title = found.title
                pending.content.body = found.body
            } catch {
                Self.log.error("code=\((error as? NotificationFetch.Failure)?.code ?? "notify_failed", privacy: .public) \(about, privacy: .public)")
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
