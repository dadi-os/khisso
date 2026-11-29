import Foundation

/// Why a wake began.
enum WakeReasonKind: String, Decodable, Sendable, Hashable {
    case message
    case schedule
    case recovery
    case steer
    case manual
}

/// The structured reason a wake began.
struct WakeReason: Decodable, Sendable, Hashable {
    let kind: WakeReasonKind
    /// The sender agent id for a message (nil for Ankur), the schedule id for a schedule, else nil.
    let ref: String?
}

/// Model usage summed over a wake's model calls.
struct WakeUsage: Decodable, Sendable, Hashable {
    /// How many model calls.
    let calls: Int
    let inputTokens: Int
    let outputTokens: Int
    let cacheWrite: Int
    let cacheRead: Int

    private enum CodingKeys: String, CodingKey {
        case calls
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheWrite = "cache_write"
        case cacheRead = "cache_read"
    }
}

/// A message as the wake routes return it. A `notice` is Hath's note to the agent
/// (a helper's report, a routine or reminder firing, the answer time, a failed run).
struct WakeMessage: Decodable, Sendable, Hashable {
    let id: String
    let seq: Int
    let kind: MessageKind
    /// What the sender says it leaves open; nil on a note or a message with none.
    let status: MessageStatus?
    /// Nil when Ankur sent it.
    let fromAgentId: String?
    /// Nil when it was sent to Ankur.
    let toAgentId: String?
    let content: String
    let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, seq, kind, status, content
        case fromAgentId = "from_agent_id"
        case toAgentId = "to_agent_id"
        case createdAt = "created_at"
    }
}

/// One wake as GET /agents/:id/wakes lists it and GET /agents/:id/wakes/:wake_id opens it.
struct WakeSummary: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let agentId: String
    let reason: WakeReason
    /// The message that opened the wake, when one did.
    let openedBy: WakeMessage?
    let startedAt: Date
    /// Nil while the wake runs.
    let endedAt: Date?
    let outcome: WakeOutcome
    /// Set when the outcome is `failed`.
    let error: String?
    let usage: WakeUsage
    let counts: WakeCounts
    /// True when the wake's activity aged out; its messages remain.
    let activityTrimmed: Bool

    private enum CodingKeys: String, CodingKey {
        case id, reason, outcome, error, usage, counts
        case agentId = "agent_id"
        case openedBy = "opened_by"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case activityTrimmed = "activity_trimmed"
    }
}
