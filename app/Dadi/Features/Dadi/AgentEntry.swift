import Foundation

/// AgentEntry is one active agent as the Agents page shows it: who it is, what Hath says it is doing (and thinking), the
/// answer-overdue fact of its job ledger, and its thread with Ankur when there is one. It is a snapshot the page builds from
/// the stores on each read; the page never keeps one.
struct AgentEntry: Identifiable, Equatable {
    let id: String
    let name: String
    /// The agent's catalogue key; empty until the roster has been read.
    let icon: String
    let presence: Presence
    /// The newest thought of the working agent.
    let thought: String?
    /// Whether the job's answer time passed with nothing sent.
    let overdue: Bool
    /// The agent's thread with Ankur; nil when they have never spoken.
    let thread: ThreadSummary?

    /// How many replies Ankur has not read.
    var unread: Int { thread?.unread ?? 0 }

    /// Whether the agent belongs in Now: it works or waits, or has replies Ankur has not read.
    var isNow: Bool { presence.state == .working || presence.state == .waiting || unread > 0 }

    /// Whether a working agent is thinking (a live thought, or Hath's activity is Thinking or not yet known) rather than working
    /// through a tool; it picks the lane mark's motion.
    var isThinking: Bool { thought != nil || presence.activity == nil || presence.activity == "Thinking" }

    /// Now's order: working, then waiting, then the rest with unread replies.
    var rank: Int {
        switch presence.state {
        case .working: return 0
        case .waiting: return 1
        case .stopped, .idle: return 2
        }
    }

    /// The tile's one line under the name: what the working agent thinks, else what Hath says is in flight, else the state's
    /// word; Waiting for the waiting agent (its target is in the hold menu's peek); Stopped; "N unread" for an idle agent, which
    /// is in Now only for its unread replies. A working or waiting agent's state wins over its unread count.
    var line: String {
        switch presence.state {
        case .working:
            return overdue ? "Answer overdue" : (thought ?? presence.activity ?? presence.state.label)
        case .waiting:
            return presence.state.label
        case .stopped, .idle:
            if presence.state == .stopped { return "Stopped" }
            return unread > 0 ? "\(unread) unread" : ""
        }
    }

    /// Everything the tile's marks say, for VoiceOver: the name, the state, the line and whether replies are unread.
    var words: String {
        var parts = [name, presence.state.words(overdue: overdue)]
        if presence.state == .working || presence.state == .waiting, line != presence.state.label, !overdue { parts.append(line) }
        if unread > 0 { parts.append("unread replies") }
        return parts.joined(separator: ", ")
    }

    /// The agents as the page lists them: exactly the conversations Hath lists (GET /threads), as Thaali's rail shows them.
    /// An agent Ankur has never messaged and that never messaged him is not on the page, even while it works; the roster
    /// only adds each agent's icon and presence (at rest until the roster is read).
    @MainActor
    static func all(agents: AgentsStore, threads: ThreadsStore) -> [AgentEntry] {
        threads.threads.map { thread in
            let record = agents.agents[thread.agentId]
            return AgentEntry(id: thread.agentId, name: thread.agentName, icon: record?.icon ?? "", presence: record?.presence ?? .quiet,
                              thought: agents.thought(of: thread.agentId), overdue: record?.running.overdue(at: .now) ?? false, thread: thread)
        }
    }
}
