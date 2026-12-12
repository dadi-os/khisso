import Foundation

/// AgentEntry is one active agent as the Agents page shows it: who it is, what Hath says it is doing, and its thread
/// with Ankur when there is one. It is a snapshot the page builds from
/// the stores on each read; the page never keeps one.
struct AgentEntry: Identifiable, Equatable {
    let id: String
    let name: String
    /// The agent's catalogue key; empty until the roster has been read.
    let icon: String
    let presence: Presence
    /// The agent's thread with Ankur; nil when they have never spoken.
    let thread: ThreadSummary?

    /// How many replies Ankur has not read.
    var unread: Int { thread?.unread ?? 0 }

    /// Whether the agent is pinned above the list: only for replies Ankur has not read. Working or waiting pins nothing.
    var isPinned: Bool { unread > 0 }

    /// Whether the agent is working or waiting now, wherever it sits on the page.
    var isBusy: Bool { presence.state == .working || presence.state == .waiting }

    /// What a working or waiting agent is doing, in Hath's own sentence (`presence.activity`: "Reading piazza.com",
    /// "Waiting on a browser helper (cse.msu.edu)"), else the state's word; nil at rest. The page has three states, idle,
    /// working and waiting: a stopped agent reads as idle.
    var doing: String? {
        isBusy ? presence.activity ?? presence.state.label : nil
    }

    /// A pinned tile's one line under the name: what the agent is doing while it works or waits, else "N unread".
    var line: String {
        doing ?? (unread > 0 ? "\(unread) unread" : "")
    }

    /// Everything the tile's marks say, for VoiceOver: the name, the state, the line and whether replies are unread.
    var words: String {
        var parts = [name, presence.state.words]
        if let doing, doing != presence.state.label { parts.append(doing) }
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
                              thread: thread)
        }
    }
}
