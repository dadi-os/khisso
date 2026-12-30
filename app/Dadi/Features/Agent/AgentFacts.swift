import Foundation

/// When an agent was last active, read from the newest page of its thread (GET /agents/:id/thread?limit=1): not read yet,
/// unreadable, never, working now, or when it last worked.
enum LastActive: Equatable {
    case reading
    case failed
    case never
    case working
    case ended(Date)

    /// From the newest page of the thread: the newest work block's end, or working now while the agent works in it; with no
    /// work on the page, when the agent last wrote to the owner; else never.
    init(newest page: ThreadPage) {
        let blocks = page.items.compactMap { if case .work(let block) = $0 { block } else { nil } }
        if let block = blocks.last {
            self = block.running ? .working : .ended(block.toAt ?? block.fromAt)
        } else if let sent = page.items.compactMap({ if case .message(let message) = $0, !message.fromUser { message } else { nil } }).last {
            self = .ended(sent.createdAt)
        } else {
            self = .never
        }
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
    /// Reports to (when the agent has a parent), Last active from its newest work ("Working now", a compact age such as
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
