import Foundation

/// What an agent is doing, as thaali words it: its one loop runs a step, it waits on a helper or another agent
/// after its wake ended, or it rests.
enum AgentState: String, Codable, Sendable, Hashable, CaseIterable {
    case working
    case waiting
    case idle

    /// The word a chip or list names the state with.
    var label: String { rawValue.capitalized }
}

/// What the job ledger adds to the state, as a fact about the job and never a count: the answer time passed with
/// nothing sent, or Ankur stopped the job.
enum AgentMark: Sendable, Hashable {
    case overdue
    case stopped
}

extension AgentRecord.Running {
    /// Working wins over waiting; no loop and no wait is idle.
    var state: AgentState {
        if working { return .working }
        return waitingOn == nil ? .idle : .waiting
    }

    /// `stopped` once the job was stopped, `overdue` when its answer time passed and nothing was sent to the
    /// requester; nil with no job or nothing to flag.
    func mark(at now: Date) -> AgentMark? {
        guard let job else { return nil }
        if job.stopped != nil { return .stopped }
        if let answerBy = job.answerBy, job.told.isEmpty, answerBy < now { return .overdue }
        return nil
    }
}

extension AgentMark {
    /// The flag as a list says it beside the state.
    var word: String {
        switch self {
        case .overdue: "answer overdue"
        case .stopped: "stopped"
        }
    }
}

extension AgentState {
    /// The state as a screen reader says it: "Working", "Waiting, answer overdue", "Idle, stopped".
    func words(_ mark: AgentMark?) -> String {
        switch mark {
        case .overdue: "\(label), answer overdue"
        case .stopped: "\(label), stopped"
        case nil: label
        }
    }
}
