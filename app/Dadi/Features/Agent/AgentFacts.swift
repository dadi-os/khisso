import Foundation

/// When an agent was last active, read from its latest run (GET /agents/:id/runs?limit=1): not read yet, unreadable, no run
/// ever, a run in progress, or when the latest run ended.
enum LastActive: Equatable {
    case reading
    case failed
    case never
    case working
    case ended(Date)

    /// The latest run of a page of one, newest first.
    init(latest run: RunSummary?) {
        guard let run else { self = .never; return }
        self = run.endedAt.map(LastActive.ended) ?? .working
    }
}

/// One labelled fact of the agent sheet.
struct AgentFact: Equatable, Identifiable {
    let label: String
    let value: String
    /// The value is this agent's name, drawn as a link that opens it.
    var agentId: String?

    var id: String { label }
}

/// The agent sheet's facts, as Thaali's popover keeps them (b72923d): the same few for every agent, static. What an agent is
/// doing is read from its presence, not from facts.
enum AgentFacts {
    /// Reports to (when the agent has a parent), Last active from its latest run ("Working now", a compact age such as
    /// "13d ago", "Never", "—" while it is read, "Unknown" when it could not be) and Created as the date alone.
    static func facts(_ agent: AgentRecord, parent: (id: String, name: String)?, lastActive: LastActive, now: Date) -> [AgentFact] {
        var facts: [AgentFact] = []
        if let parent { facts.append(AgentFact(label: "Reports to", value: parent.name, agentId: parent.id)) }
        facts.append(AgentFact(label: "Last active", value: lastActiveText(lastActive, now: now)))
        facts.append(AgentFact(label: "Created", value: agent.createdAt.formatted(.dateTime.day().month(.abbreviated).year())))
        return facts
    }

    /// The Last active value for `lastActive`.
    static func lastActiveText(_ lastActive: LastActive, now: Date) -> String {
        switch lastActive {
        case .reading: "—"
        case .failed: "Unknown"
        case .never: "Never"
        case .working: "Working now"
        case .ended(let at): RelativeAge.text(at, now: now)
        }
    }
}
