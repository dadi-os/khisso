import Foundation

/// The job ledger as the agent sheet reads it: the agent's tone, the ask that opened its job.
struct AgentBrief: Equatable {
    /// Who gave the agent the job and what they said.
    struct Ask: Equatable {
        /// `You`, an agent id, or `Routine` when the agent started the run itself.
        let who: String
        let at: Date
        let text: String
        let routine: Bool
    }

    /// What Hath says the agent is doing.
    let tone: AgentState
    let ask: Ask?

    /// The ask of a job: whose message opened it, and what it said.
    static func ask(_ job: JobLedger, agentId: String) -> Ask {
        let routine = job.requester == agentId
        return Ask(who: routine ? "Routine" : job.requester ?? "You", at: job.opened.at, text: job.opened.content, routine: routine)
    }

    /// The agent's job ledger as the sheet reads it, under the state Hath's presence gives; the ledger's rows read as
    /// given, never as a count of what needs Ankur.
    static func of(_ agent: AgentRecord, now: Date) -> AgentBrief {
        let job = agent.running.job
        let tone = agent.presence.state
        return AgentBrief(
            tone: tone,
            ask: job.map { ask($0, agentId: agent.id) }
        )
    }
}
