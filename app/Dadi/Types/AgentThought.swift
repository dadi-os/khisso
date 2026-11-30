import Foundation

/// One `agent_thought` event: the last 280 characters of a working agent's summarized thinking in step `step` of wake
/// `wakeId`, at most once a second. Shown while the agent works and cleared on the next step or state change.
struct AgentThought: Sendable, Hashable {
    let agentId: String
    let wakeId: String
    /// The wake's model call, counted from 1.
    let step: Int
    /// The thinking so far, cut at a word with a leading ellipsis when cut.
    let text: String
    let at: Date
}
