import Foundation

/// Where a Stop is, for the page's toast: in flight (neither set), Hath's answer (whose `haltFailed` is never hidden) or why
/// it failed.
struct StopNotice: Identifiable, Equatable {
    let id = UUID()
    let agentId: String
    let result: StopResult?
    let error: String?
}

/// The agents as Hath lists them, and what each is doing: the roster with its `presence` moved by `agent_presence` between
/// reads, the live thought of each working agent, and what a thread and an agent's sheet read (its thread, its work blocks,
/// logs and reminders) or do (stop it, halt a session, cancel a reminder).
@MainActor
@Observable
final class AgentsStore {
    private let hath: HathClient

    /// Every agent as Hath last listed it, its `presence` moved by `agent_presence` between reads.
    private(set) var agents: [String: AgentRecord] = [:]
    /// Per agent, bumped on each `work_changed` (at most once a second while it works, and once as it goes idle), so an open
    /// thread reads its newest page and its open trailing block again.
    private(set) var workChanges: [String: Int] = [:]
    /// Per agent, the thinking of its model call in flight (ThoughtStitcher), until a read of its block drops it.
    private(set) var thoughts: [String: HeldThought] = [:]
    /// Bumped when a reminder changes, so an open agent sheet reads them again.
    private(set) var scheduleChanges = 0
    /// What the last Stop came to; shown as a toast.
    private(set) var stopNotice: StopNotice?
    /// Why the roster could not be read; shown as a toast.
    private(set) var sideProblem: String?

    /// A store over `hath`; `seeded` starts it from the agents Hath last listed on this phone.
    init(hath: HathClient, seeded: Bool = false) {
        self.hath = hath
        if seeded, let kept = HathClient.cachedAgents() {
            agents = Dictionary(kept.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// Whether `agentId` is an agent that can still be messaged.
    func isActive(_ agentId: String) -> Bool { agents[agentId]?.active == true }

    /// What Hath says `agentId` is doing; at rest for an agent not listed.
    func presence(of agentId: String) -> Presence { agents[agentId]?.presence ?? .quiet }

    /// The icon `agentId` chose; the catalogue's unknown mark for an agent not listed yet.
    func icon(of agentId: String) -> String { agents[agentId]?.icon ?? "" }

    /// Reads the roster, replacing what each agent is doing with what Hath reports.
    func loadRoster() async throws {
        let listed = try await hath.agents()
        agents = Dictionary(uniqueKeysWithValues: listed.map { ($0.id, $0) })
    }

    /// Reads the roster again, saying why it could not be read.
    func refresh() async {
        do {
            try await loadRoster()
        } catch is CancellationError {
            return
        } catch {
            sideProblem = "Couldn't read the agents: \(error.localizedDescription)"
        }
    }

    /// `agentId`'s reminders, next run first.
    func reminders(agentId: String) async throws -> [Reminder] { try await hath.reminders(agentId: agentId).reminders }

    /// Cancels a reminder.
    func cancelReminder(_ id: String) async throws { try await hath.cancelReminder(id) }

    /// Stops the agent's work and the helper tasks it started, keeping where the stop is for the toast (in flight, then what Hath
    /// answered or why it failed), and reads the roster again.
    func stop(agentId: String) async {
        stopNotice = StopNotice(agentId: agentId, result: nil, error: nil)
        do {
            stopNotice = StopNotice(agentId: agentId, result: try await hath.stop(agentId: agentId), error: nil)
        } catch {
            stopNotice = StopNotice(agentId: agentId, result: nil, error: error.localizedDescription)
        }
        await refresh()
    }

    /// Halts the session `taskId` of `agentId`.
    func haltSession(agentId: String, taskId: String) async throws { try await hath.haltSession(agentId: agentId, taskId: taskId) }

    /// A page of `agentId`'s thread, the newest when `before` is nil.
    func thread(agentId: String, limit: Int, before: String? = nil) async throws -> ThreadPage {
        try await hath.thread(agentId: agentId, limit: limit, before: before)
    }

    /// A page of a work block's newest entries before `before` (an `ord`), the newest when nil.
    func work(agentId: String, workId: String, limit: Int, before: Int? = nil) async throws -> WorkPage {
        try await hath.work(agentId: agentId, workId: workId, limit: limit, before: before)
    }

    /// One activity log entry.
    func log(agentId: String, logId: String) async throws -> LogRecord {
        try await hath.log(agentId: agentId, logId: logId)
    }

    /// Applies one of Hath's events to the roster, the work changes and the live thoughts.
    func apply(_ event: HathEvent) async {
        switch event {
        case .message(_, let message):
            if !message.fromUser { await refresh() }
        case .workChanged(let agentId):
            workChanges[agentId, default: 0] += 1
        case .schedulesChanged:
            scheduleChanges += 1
        case .agentPresence(let agentId, let presence):
            guard var agent = agents[agentId] else { return await refresh() }
            agent.presence = presence
            agents[agentId] = agent
        case .agentThought(let agentId, let thought):
            thoughts[agentId] = ThoughtStitcher.next(thoughts[agentId], thought)
        case .threadRead, .routerStarted, .routerFinished, .routerFailed, .unhandled:
            break
        }
    }

    /// Takes the call in flight as a read of the agent's running block has it (`in_flight`), so a written step stops showing as
    /// live (none drops what is held) and a block opened mid-thought shows all of it.
    func seedThought(agentId: String, inFlight: WorkPage.InFlight?) {
        thoughts[agentId] = ThoughtStitcher.seeded(inFlight)
    }

    /// Forgets every held thought, as a reconnected stream must (Hath's step numbers start again after a restart).
    func dropThoughts() {
        thoughts = [:]
    }
}
