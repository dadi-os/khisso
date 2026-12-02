import Foundation

/// A block of an agent's work between two thread messages (or before the first, or after the newest), as /thread serves it:
/// when it began and ended, the time it spent working (gaps between stretches left out), its tool calls (`yield` left out),
/// its model usage, and whether the agent is working in it now and whether its latest stretch failed.
struct WorkBlock: Decodable, Sendable, Hashable, Identifiable {
    /// "work-<seq>" (the thread message it follows) or "work-start"; stable while it grows.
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
    /// The block's latest stretch of work ended on an error.
    let failed: Bool

    /// The seq of the thread message the block follows; nil for the block before the first ("work-start").
    var after: Int? { id.hasPrefix("work-") ? Int(id.dropFirst("work-".count)) : nil }

    /// The id of the block that follows the message `seq`, or the one before the first message when nil.
    static func id(after seq: Int?) -> String { seq.map { "work-\($0)" } ?? "work-start" }
}

/// Model usage summed over a block's model turns.
struct WorkUsage: Decodable, Sendable, Hashable {
    /// How many model calls.
    let calls: Int
    let inputTokens: Int
    let outputTokens: Int
    let cacheWrite: Int
    let cacheRead: Int

    /// Every token the calls moved through the model: input, output, and the cache written and read.
    var total: Int { inputTokens + outputTokens + cacheWrite + cacheRead }
}
