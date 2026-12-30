import Foundation

/// AgentEntry is one active agent as the Agents page shows it: who it is, what Hath says it is doing, and its thread
/// with the owner when there is one. It is a snapshot the page builds from
/// the stores on each read; the page never keeps one.
struct AgentEntry: Identifiable, Equatable {
    let id: String
    let name: String
    let presence: Presence
    /// The agent's thread with the owner; nil when they have never spoken.
    let thread: ThreadSummary?

    /// How many replies the owner has not read.
    var unread: Int { thread?.unread ?? 0 }

    /// Whether the agent is pinned above the list: only for replies the owner has not read. Working or waiting pins nothing.
    var isPinned: Bool { unread > 0 }

    /// Whether the agent is working or waiting now, wherever it sits on the page.
    var isBusy: Bool { presence.state == .working || presence.state == .waiting }

    /// What a working or waiting agent is doing, in Hath's own sentence (`presence.activity`: "Reading piazza.com",
    /// "Waiting on a browser helper (cs.example.edu)"), else the state's word; nil at rest. The page has three states, idle,
    /// working and waiting: a stopped agent reads as idle.
    var doing: String? {
        isBusy ? presence.activity ?? presence.state.label : nil
    }

    /// What VoiceOver says after the name: the state and what it is doing while busy, the unread count while replies wait, else
    /// when the agent last wrote and what.
    var spoken: String {
        var parts: [String] = []
        if let doing {
            parts.append(presence.state.words)
            if doing != presence.state.label { parts.append(doing) }
        }
        if unread > 0 {
            parts.append(unread == 1 ? "1 unread reply" : "\(unread) unread replies")
        } else if !isBusy, let thread {
            parts += [AgentGroups.when(thread.lastAt), Agent.preview(thread.lastMessage)]
        }
        return parts.joined(separator: ", ")
    }

    /// The agents as the page lists them: exactly the conversations Hath lists (GET /threads), as Thaali's rail shows them.
    /// An agent the owner has never messaged and that never messaged him is not on the page, even while it works; the roster
    /// only adds each agent's presence (at rest until the roster is read).
    @MainActor
    static func all(agents: AgentsStore, threads: ThreadsStore) -> [AgentEntry] {
        threads.threads.map { thread in
            let record = agents.agents[thread.agentId]
            return AgentEntry(id: thread.agentId, name: thread.agentName, presence: record?.presence ?? .quiet,
                              thread: thread)
        }
    }
}
