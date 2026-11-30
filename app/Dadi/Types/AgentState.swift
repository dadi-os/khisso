import Foundation

/// What an agent is doing, as Hath's `presence.state` says it, in Hath's order: its loop holds the lock (working), the
/// job of its current wake was stopped, it watches a helper or another agent (waiting), or it rests. The client never
/// derives it; it is read from `presence` and moved by `agent_presence`.
enum AgentState: String, Codable, Sendable, Hashable, CaseIterable {
    case working
    case stopped
    case waiting
    case idle

    /// The word a menu or list names the state with.
    var label: String { rawValue.capitalized }
}

extension AgentState {
    /// The state as a screen reader says it: "Working", "Waiting", "Stopped", "Idle".
    var words: String { label }
}
