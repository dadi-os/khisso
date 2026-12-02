import Foundation

/// A message as the run routes return it. A `notice` is Hath's note to the agent (a helper's report, a wait's timeout, an
/// async result, a failure, a restart); a `reminder` is a reminder firing, a message from the agent to itself.
struct RunMessage: Decodable, Sendable, Hashable {
    let id: String
    let seq: Int
    let kind: MessageKind
    /// Nil when Ankur sent it.
    let fromAgentId: String?
    /// Nil when it was sent to Ankur.
    let toAgentId: String?
    let content: String
    let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, seq, kind, content
        case fromAgentId = "from_agent_id"
        case toAgentId = "to_agent_id"
        case createdAt = "created_at"
    }
}

/// Model usage summed over a run's model calls.
struct RunUsage: Decodable, Sendable, Hashable {
    /// How many model calls it made.
    let calls: Int
    let inputTokens: Int
    let outputTokens: Int
    let cacheWrite: Int
    let cacheRead: Int

    /// Every token the run's calls moved through the model: input, output, and the cache written and read.
    var total: Int { inputTokens + outputTokens + cacheWrite + cacheRead }

    private enum CodingKeys: String, CodingKey {
        case calls
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheWrite = "cache_write"
        case cacheRead = "cache_read"
    }
}

/// One run of an agent (a stretch of work from what started it to where it stopped), as GET /agents/:id/runs lists it and
/// GET /agents/:id/runs/:run_id opens it.
struct RunSummary: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let agentId: String
    let startedAt: Date
    /// Nil while it runs.
    let endedAt: Date?
    let outcome: RunOutcome
    /// Set when the outcome is `failed`.
    let error: String?
    let counts: RunCounts
    let usage: RunUsage
    /// True when the run's activity aged out; its messages remain.
    let activityTrimmed: Bool

    private enum CodingKeys: String, CodingKey {
        case id, outcome, error, counts, usage
        case agentId = "agent_id"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case activityTrimmed = "activity_trimmed"
    }
}
