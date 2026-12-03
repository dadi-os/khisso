import Foundation

/// A block of an agent's work between two thread messages (or before the first, or after the newest), as /thread serves it
/// (hath docs/thread-api.md): its summary over the whole block (when it began and ended, the time it spent working with gaps
/// left out, its tool calls without `yield`, its model usage, whether the agent works in it now and whether its newest entry
/// is a failure), the block's entries on this page, and the model call in flight while it runs.
struct WorkBlock: Decodable, Sendable, Hashable, Identifiable {
    /// "work-<seq>" (the thread message it follows) or "work-start"; stable while it grows and after it closes.
    let id: String
    let fromAt: Date
    /// Nil while it runs.
    let toAt: Date?
    /// Milliseconds spent working.
    let activeMs: Int
    /// Tool calls made, `yield` left out.
    let toolCalls: Int
    let usage: WorkUsage
    /// The agent is working in this block now.
    let running: Bool
    /// The block's newest entry is a failure.
    let failed: Bool
    /// The block's entries held, oldest first by `ord`. A long block spans pages, so its oldest may be on an older page.
    var entries: [WorkEntry]
    /// The model call the agent has out, on the running block; nil otherwise.
    var inFlight: WorkInFlight?

    private enum CodingKeys: String, CodingKey {
        case id, usage, running, failed, entries
        case fromAt = "from_at", toAt = "to_at", activeMs = "active_ms", toolCalls = "tool_calls", inFlight = "in_flight"
    }

    /// The seq of the thread message the block follows; nil for the block before the first ("work-start").
    var after: Int? { id.hasPrefix("work-") ? Int(id.dropFirst("work-".count)) : nil }

    /// The id of the block that follows the message `seq`, or the one before the first message when nil.
    static func id(after seq: Int?) -> String { seq.map { "work-\($0)" } ?? "work-start" }

    /// The thinking of each of its turns that thought, oldest first, keyed by the turn's `ord`.
    var thoughts: [(ord: Int, text: String)] {
        entries.compactMap { if case .turn(let turn) = $0, let thinking = turn.thinking, !thinking.isEmpty { (turn.ord, thinking) } else { nil } }
    }
}

/// Model usage summed over a block's model turns.
struct WorkUsage: Decodable, Sendable, Hashable {
    /// How many model calls.
    let calls: Int
    let inputTokens: Int
    let outputTokens: Int
    let cacheWrite: Int
    let cacheRead: Int

    private enum CodingKeys: String, CodingKey {
        case calls
        case inputTokens = "input_tokens", outputTokens = "output_tokens", cacheWrite = "cache_write", cacheRead = "cache_read"
    }

    /// Every token the calls moved through the model: input, output, and the cache written and read.
    var total: Int { inputTokens + outputTokens + cacheWrite + cacheRead }
}
