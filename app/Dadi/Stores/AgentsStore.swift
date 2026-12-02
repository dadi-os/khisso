import Foundation

/// A run that ended failed; its timeline has the reason.
struct RunFailure: Identifiable, Equatable {
    let id = UUID()
    let agentId: String
}

/// Where a Stop is, for the page's toast: in flight (neither set), Hath's answer (whose `haltFailed` is never hidden) or why
/// it failed.
struct StopNotice: Identifiable, Equatable {
    let id = UUID()
    let agentId: String
    let result: StopResult?
    let error: String?
}

/// The agents as Hath lists them, and what each is doing: the roster with its `presence` moved by `agent_presence` between
/// reads, the live counts of the runs in flight, and everything an agent's sheet
/// reads (its runs, logs and reminders) or does (stop it, halt a session, cancel a reminder).
@MainActor
@Observable
final class AgentsStore {
    private let hath: HathClient

    /// Every agent as Hath last listed it, its `presence` moved by `agent_presence` between reads.
    private(set) var agents: [String: AgentRecord] = [:]
    /// Per agent, bumped when a run starts or ends, so an open thread reads its runs again.
    private(set) var runChanges: [String: Int] = [:]
    /// Per agent, bumped at most once per `liveDelay` while a run runs (on `run_activity`, `agent_thought` and a working
    /// `agent_presence`, since Hath sends `run_activity` only when a message moves), so an open running run reads again.
    private(set) var runLive: [String: Int] = [:]
    /// Per agent, all of its running run's step in flight's thinking seen so far (ThoughtStitcher), until the run ends:
    /// one buffer per running run, so reopening the sheet mid-thought shows what was seen.
    private(set) var thoughts: [String: HeldThought] = [:]
    /// The agents with a live bump waiting out `liveDelay`.
    private var livePending: Set<String> = []
    /// The least time between two live reads of an agent's running run.
    static let liveDelay: Duration = .seconds(1)
    /// Bumped when a reminder changes, so an open agent sheet reads them again.
    private(set) var scheduleChanges = 0
    /// The newest run that failed, so the app can say whose run it was.
    private(set) var runFailure: RunFailure?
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

    /// Stops the agent's run and the helper tasks it started, keeping where the stop is for the toast (in flight, then what Hath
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

    /// A page of `agentId`'s runs, newest first, before `before` when given.
    func runs(agentId: String, limit: Int, before: RunCursor? = nil) async throws -> RunPage {
        try await hath.runs(agentId: agentId, limit: limit, before: before)
    }

    /// One run with its messages and model turns.
    func run(agentId: String, runId: String) async throws -> RunDetail {
        try await hath.run(agentId: agentId, runId: runId)
    }

    /// One activity log entry.
    func log(agentId: String, logId: String) async throws -> LogRecord {
        try await hath.log(agentId: agentId, logId: logId)
    }

    /// Applies one of Hath's events to the roster and the runs.
    func apply(_ event: HathEvent) async {
        switch event {
        case .message(_, let message):
            if !message.fromUser { await refresh() }
        case .runStarted(let agentId, _):
            runChanges[agentId, default: 0] += 1
            await refresh()
        case .runActivity(let agentId, _):
            nudge(agentId)
        case .runEnded(let agentId, _, let outcome):
            thoughts[agentId] = nil
            runChanges[agentId, default: 0] += 1
            if outcome == .failed { runFailure = RunFailure(agentId: agentId) }
            await refresh()
        case .schedulesChanged:
            scheduleChanges += 1
        case .agentPresence(let agentId, let presence):
            guard var agent = agents[agentId] else { return await refresh() }
            agent.presence = presence
            agents[agentId] = agent
            if presence.state == .working { nudge(agentId) }
        case .agentThought(let agentId, let thought):
            thoughts[agentId] = ThoughtStitcher.next(thoughts[agentId], thought)
            nudge(agentId)
        case .threadRead, .routerStarted, .routerFinished, .routerFailed, .unhandled:
            break
        }
    }

    /// Takes a running run's step in flight as Hath read it (`in_flight`), so a sheet opened mid-thought shows all of it.
    func seedThought(agentId: String, runId: String, inFlight: RunDetail.InFlight) {
        thoughts[agentId] = ThoughtStitcher.seeded(thoughts[agentId], runId: runId, step: inFlight.step, thinking: inFlight.thinking, startedAt: inFlight.startedAt)
    }

    /// Bumps `runLive` for `agentId` once `liveDelay` has passed, folding every nudge in between into that one (trailing).
    private func nudge(_ agentId: String) {
        guard livePending.insert(agentId).inserted else { return }
        Task {
            try? await Task.sleep(for: Self.liveDelay)
            livePending.remove(agentId)
            runLive[agentId, default: 0] += 1
        }
    }
}
