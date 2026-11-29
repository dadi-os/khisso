import Foundation

/// The job ledger as the agent sheet reads it: the agent's tone, the ask that opened its job and the answer clock.
struct AgentBrief: Equatable {
    /// The one word the sheet's top reads as.
    /// What an agent's brief says about its mood.
    enum Tone: Equatable {
        case working, waiting, idle, stopped
    }

    /// Who gave the agent the job and what they said.
    struct Ask: Equatable {
        /// `You`, an agent id, or `Routine` when the agent started the run itself.
        let who: String
        let at: Date
        let text: String
        let routine: Bool
    }

    /// Where the answer stands against its due time.
    struct AnswerBy: Equatable {
        let overdue: Bool
        let label: String
    }

    let tone: Tone
    let ask: Ask?
    /// Nil once the requester has been told, once the job is stopped, and for jobs with no answer time.
    let answerBy: AnswerBy?

    /// The answer clock: "Answer due in 3m", or "Answer 2m overdue" once it passed.
    static func answerBy(_ job: JobLedger, now: Date) -> AnswerBy? {
        guard let due = job.answerBy, job.told.isEmpty else { return nil }
        let seconds = due.timeIntervalSince(now)
        return seconds >= 0
            ? AnswerBy(overdue: false, label: "Answer due in \(WakeFormat.span(seconds))")
            : AnswerBy(overdue: true, label: "Answer \(WakeFormat.span(-seconds)) overdue")
    }

    /// The ask of a job: whose message opened it, and what it said.
    static func ask(_ job: JobLedger, agentId: String) -> Ask {
        let routine = job.requester == agentId
        return Ask(who: routine ? "Routine" : job.requester ?? "You", at: job.opened.at, text: job.opened.content, routine: routine)
    }

    /// The agent's job ledger as the sheet reads it. Stopped wins over a wait; a running loop wins over a stopped
    /// job it has moved past; the ledger's rows read as given, never as a count of what needs Ankur.
    static func of(_ agent: AgentRecord, now: Date) -> AgentBrief {
        let running = agent.running
        let job = running.job
        let tone: Tone = running.working ? .working : job?.stopped != nil ? .stopped : running.waitingOn != nil ? .waiting : .idle
        return AgentBrief(
            tone: tone,
            ask: job.map { ask($0, agentId: agent.id) },
            answerBy: job == nil || tone == .stopped ? nil : answerBy(job!, now: now)
        )
    }
}
