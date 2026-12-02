import Foundation

/// A wake that ended failed; its timeline has the reason.
struct WakeFailure: Identifiable, Equatable {
    let id = UUID()
    let agentId: String
}

/// The agents as Hath lists them, and what each is doing: the roster with its `presence` moved by `agent_presence` between
/// reads, the live counts of the wakes in flight, and everything an agent's sheet
/// reads (its wakes, logs and reminders) or does (stop it, halt a session, cancel a reminder).
@MainActor
@Observable
final class AgentsStore {
    private let hath: HathClient

    /// Every agent as Hath last listed it, its `presence` moved by `agent_presence` between reads.
    private(set) var agents: [String: AgentRecord] = [:]
    /// What each running wake has done so far, from `wake_activity`.
    private(set) var liveCounts: [String: WakeCounts] = [:]
    /// Per agent, bumped on each wake event, so an open agent sheet reads its wakes again.
    private(set) var wakeChanges: [String: Int] = [:]
    /// Per agent, bumped at most once per `liveDelay` while a wake runs (on `wake_activity`, `agent_thought` and a working
    /// `agent_presence`, since Hath sends `wake_activity` only when a message moves), so an open running wake reads again.
    private(set) var wakeLive: [String: Int] = [:]
    /// Per agent, all of its running wake's step in flight's thinking seen so far (ThoughtStitcher), until the wake ends:
    /// one buffer per running wake, so reopening the sheet mid-thought shows what was seen.
    private(set) var thoughts: [String: HeldThought] = [:]
    /// The agents with a live bump waiting out `liveDelay`.
    private var livePending: Set<String> = []
    /// The least time between two live reads of an agent's running wake.
    static let liveDelay: Duration = .milliseconds(400)
    /// Bumped when a reminder changes, so an open agent sheet reads them again.
    private(set) var scheduleChanges = 0
    /// The newest wake that failed, so the app can say whose run it was.
    private(set) var wakeFailure: WakeFailure?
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

    /// The job ledger of `agentId`'s current wake; empty for an agent not listed.
    func running(of agentId: String) -> AgentRecord.Running { agents[agentId]?.running ?? .quiet }

    /// What Hath says `agentId` is doing; at rest for an agent not listed.
    func presence(of agentId: String) -> Presence { agents[agentId]?.presence ?? .quiet }

    /// The icon `agentId` chose; the catalogue's unknown mark for an agent not listed yet.
    func icon(of agentId: String) -> String { agents[agentId]?.icon ?? "" }


    /// What the wake running now on `agentId` has done so far.
    func counts(of agentId: String) -> WakeCounts? { liveCounts[agentId] }

    /// Reads the roster, replacing what each agent is doing with what Hath reports.
    func loadRoster() async throws {
        let listed = try await hath.agents()
        agents = Dictionary(uniqueKeysWithValues: listed.map { ($0.id, $0) })
        liveCounts = liveCounts.filter { agents[$0.key]?.presence.state == .working }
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

    /// Stops `agentId`'s running wake.
    func stop(agentId: String) async throws -> StopResult { try await hath.stop(agentId: agentId) }

    /// Halts the session `taskId` of `agentId`.
    func haltSession(agentId: String, taskId: String) async throws { try await hath.haltSession(agentId: agentId, taskId: taskId) }

    /// A page of `agentId`'s wakes, newest first, before `before` when given.
    func wakes(agentId: String, limit: Int, before: WakeCursor? = nil) async throws -> WakePage {
        try await hath.wakes(agentId: agentId, limit: limit, before: before)
    }

    /// One wake with its messages and model turns.
    func wake(agentId: String, wakeId: String) async throws -> WakeDetail {
        try await hath.wake(agentId: agentId, wakeId: wakeId)
    }

    /// One activity log entry.
    func log(agentId: String, logId: String) async throws -> LogRecord {
        try await hath.log(agentId: agentId, logId: logId)
    }

    /// Applies one of Hath's events to the roster and the wakes.
    func apply(_ event: HathEvent) async {
        switch event {
        case .message(_, let message):
            if !message.fromUser { await refresh() }
        case .wakeStarted(let agentId, _):
            liveCounts[agentId] = WakeCounts.none
            wakeChanges[agentId, default: 0] += 1
            await refresh()
        case .wakeActivity(let agentId, _, let counts):
            liveCounts[agentId] = counts
            nudge(agentId)
        case .wakeEnded(let agentId, _, let outcome):
            liveCounts[agentId] = nil
            thoughts[agentId] = nil
            wakeChanges[agentId, default: 0] += 1
            if outcome == .failed { wakeFailure = WakeFailure(agentId: agentId) }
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

    /// Takes a running wake's step in flight as Hath read it (`in_flight`), so a sheet opened mid-thought shows all of it.
    func seedThought(agentId: String, wakeId: String, inFlight: WakeDetail.InFlight) {
        thoughts[agentId] = ThoughtStitcher.seeded(thoughts[agentId], wakeId: wakeId, step: inFlight.step, thinking: inFlight.thinking, startedAt: inFlight.startedAt)
    }

    /// Bumps `wakeLive` for `agentId` once `liveDelay` has passed, folding every nudge in between into that one (trailing).
    private func nudge(_ agentId: String) {
        guard livePending.insert(agentId).inserted else { return }
        Task {
            try? await Task.sleep(for: Self.liveDelay)
            livePending.remove(agentId)
            wakeLive[agentId, default: 0] += 1
        }
    }
}
