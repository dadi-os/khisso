import Foundation

/// The notification category of an agent's message: the one that offers Reply. The extension sets it on the content it
/// rewrites and the app registers its actions under it.
enum PushCategory {
    /// The category's identifier.
    static let message = "dadi.message"
    /// The Reply text-input action's identifier.
    static let reply = "dadi.reply"
}

/// What Hath's APNs pushes carry for the app. An alert names the thread and the message by id only, because message text
/// must not pass through Apple; the clear push, silent, tells the app which delivered notifications of a thread are read.
enum PushPayload: Equatable, Sendable {
    /// An agent's message to the owner: its agent and its seq.
    case message(agentId: String, seq: Int)
    /// One of Hath's other notifications, read back by `id`; `agentId` is the agent it is about, when it is about one.
    case notice(id: String, kind: Kind, agentId: String?)
    /// The thread of `agentId` is read through `readSeq`.
    case clear(agentId: String, readSeq: Int)

    /// What Hath notifies besides messages (its `notification` kinds).
    enum Kind: String, Sendable {
        case agentError = "agent_error"
        case routeFailed = "route_failed"
        case planSoon = "plan_soon"
    }

    /// The payload in a notification's or a remote notification's `userInfo`; nil when it is neither.
    init?(userInfo: [AnyHashable: Any]) {
        if let clear = userInfo["clear"] as? [String: Any] {
            guard let agentId = clear["agent_id"] as? String, let readSeq = Self.integer(clear["read_seq"]) else { return nil }
            self = .clear(agentId: agentId, readSeq: readSeq)
        } else if let id = userInfo["notification_id"] as? String {
            guard let kind = (userInfo["kind"] as? String).flatMap(Kind.init(rawValue:)) else { return nil }
            self = .notice(id: id, kind: kind, agentId: userInfo["agent_id"] as? String)
        } else {
            guard let agentId = userInfo["agent_id"] as? String, let seq = Self.integer(userInfo["seq"]) else { return nil }
            self = .message(agentId: agentId, seq: seq)
        }
    }

    private static func integer(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue
    }
}
