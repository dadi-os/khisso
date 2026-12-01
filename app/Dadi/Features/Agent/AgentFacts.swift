import Foundation

/// The clock words the agent sheet uses (relative ages are ``RelativeAge``'s).
enum AgentTime {
    /// A time of day: "4:18 AM".
    static func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute())
    }

    /// The clock time of `date`, with the day when it is not today: "Tue, Nov 17, 4:00 PM".
    static func clockWithDay(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        calendar.isDate(date, inSameDayAs: now) ? clock(date) : "\(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())), \(clock(date))"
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
/// doing is read from its current wake, not from facts.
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
