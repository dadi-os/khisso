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

    /// Whether the agent belongs in Now: it works or waits, has unread replies, or its newest message leaves something open.
    var isNow: Bool { presence.state == .working || presence.state == .waiting || unread > 0 || presence.standing != nil }

    /// Whether a working agent is thinking (a live thought, or Hath's activity is Thinking or not yet known) rather than working
    /// through a tool; it picks the lane mark's motion.
    var isThinking: Bool { thought != nil || presence.activity == nil || presence.activity == "Thinking" }

    /// Now's order: open standings first, then working, waiting and unread.
    var rank: Int {
        if presence.standing != nil { return 0 }
        switch presence.state {
        case .working: return 1
        case .waiting: return 2
        case .stopped, .idle: return 3
        }
    }

    /// The tile's one line under the name: what the working agent thinks, else what Hath says is in flight, else the state's
    /// word; Waiting for the waiting agent (its target is in the hold menu's peek); else the standing, the unread count or the state at rest.
    var line: String {
        switch presence.state {
        case .working:
            return overdue ? "Answer overdue" : (thought ?? presence.activity ?? presence.state.label)
        case .waiting:
            return presence.state.label
        case .stopped, .idle:
            if let standing = presence.standing { return standing.kind.words }
            if unread > 0 { return unread == 1 ? "1 new reply" : "\(unread) new replies" }
            return presence.state == .stopped ? "Stopped" : "Idle"
        }
    }

    /// Everything the tile's marks say, for VoiceOver: the name, the state, the line, the standing and the unread count.
    var words: String {
        var parts = [name, presence.state.words(overdue: overdue)]
        if presence.state == .working || presence.state == .waiting, line != presence.state.label, !overdue { parts.append(line) }
        if let standing = presence.standing { parts.append(standing.kind.words) }
        if unread > 0 { parts.append("\(unread) unread") }
        return parts.joined(separator: ", ")
    }

    /// The active agents as the page lists them: every active agent Hath lists, plus any agent with a thread that the roster
    /// has not been read for yet (so the page is never empty while only the roster is missing). A retired agent is not one.
    @MainActor
    static func all(agents: AgentsStore, threads: ThreadsStore) -> [AgentEntry] {
        let byAgent = Dictionary(threads.threads.map { ($0.agentId, $0) }, uniquingKeysWith: { first, _ in first })
        let listed = agents.agents.values.filter(\.active).map { record in
            AgentEntry(id: record.id, name: byAgent[record.id]?.agentName ?? record.name, icon: record.icon, presence: record.presence,
                       thought: agents.thought(of: record.id), overdue: record.running.overdue(at: .now), thread: byAgent[record.id])
        }
        let unlisted = threads.threads.filter { agents.agents[$0.agentId] == nil }.map { thread in
            AgentEntry(id: thread.agentId, name: thread.agentName, icon: "", presence: .quiet, thought: nil, overdue: false, thread: thread)
        }
        return listed + unlisted
    }
}
