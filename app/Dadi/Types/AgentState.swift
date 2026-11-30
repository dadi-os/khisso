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

extension AgentRecord.Running {
    /// Whether the job's answer time passed with nothing sent to the requester: a fact of the job ledger, not a state.
    func overdue(at now: Date) -> Bool {
        guard let job, job.stopped == nil, let answerBy = job.answerBy else { return false }
        return job.told.isEmpty && answerBy < now
    }
}

extension AgentState {
    /// The state as a screen reader says it: "Working", "Working, answer overdue", "Stopped".
    func words(overdue: Bool) -> String { overdue ? "\(label), answer overdue" : label }
}
