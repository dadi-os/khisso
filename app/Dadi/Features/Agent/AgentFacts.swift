import Foundation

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
    /// Reports to (when the agent has a parent), Last active as a compact age ("13d ago") and Created as the date alone.
    static func facts(_ agent: AgentRecord, parent: (id: String, name: String)?, now: Date) -> [AgentFact] {
        var facts: [AgentFact] = []
        if let parent { facts.append(AgentFact(label: "Reports to", value: parent.name, agentId: parent.id)) }
        facts.append(AgentFact(label: "Last active", value: RelativeAge.text(agent.updatedAt, now: now)))
        facts.append(AgentFact(label: "Created", value: agent.createdAt.formatted(.dateTime.day().month(.abbreviated).year())))
        return facts
    }
}
