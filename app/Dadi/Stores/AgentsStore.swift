import Foundation

/// A wake that ended failed; its timeline has the reason.
struct WakeFailure: Identifiable, Equatable {
    let id = UUID()
    let agentId: String
}

/// The agents as Hath lists them, and what each is doing: the roster with its running state moved by wake events between
/// reads, the live counts of the wakes in flight, and everything an agent's sheet reads (its wakes, logs, routines and
/// standing) or does (stop it, halt a session, cancel a routine or reminder).
@MainActor
@Observable
final class AgentsStore {
    private let hath: HathClient

    /// Every agent as Hath last listed it, its `running` moved by wake events between reads.
    private(set) var agents: [String: AgentRecord] = [:]
    /// What each running wake has done so far, from `wake_activity`.
    private(set) var liveCounts: [String: WakeCounts] = [:]
    /// Per agent, bumped on each wake event, so an open agent sheet reads its wakes again.
    private(set) var wakeChanges: [String: Int] = [:]
    /// Bumped when a routine or reminder changes, so an open agent sheet reads them again.
    private(set) var scheduleChanges = 0
    /// The newest wake that failed, so the app can say whose run it was.
    private(set) var wakeFailure: WakeFailure?
    /// Why the roster could not be read; shown as a toast.
    private(set) var sideProblem: String?

    init(hath: HathClient) {
        self.hath = hath
    }

    /// Whether `agentId` is an agent that can still be messaged.
    func isActive(_ agentId: String) -> Bool { agents[agentId]?.active == true }

    /// What `agentId` is doing; at rest for an agent not listed.
    func running(of agentId: String) -> AgentRecord.Running { agents[agentId]?.running ?? .quiet }

    /// What the wake running now on `agentId` has done so far.
    func counts(of agentId: String) -> WakeCounts? { liveCounts[agentId] }

    /// Reads the roster, replacing what each agent is doing with what Hath reports.
    func loadRoster() async throws {
        let listed = try await hath.agents()
        agents = Dictionary(uniqueKeysWithValues: listed.map { ($0.id, $0) })
        liveCounts = liveCounts.filter { agents[$0.key]?.running.working == true }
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

    /// What `agentId`'s thread still waits on.
    func standing(agentId: String) async throws -> Standing? { try await hath.standing(agentId: agentId) }

    /// `agentId`'s routines and reminders.
    func routines(agentId: String) async throws -> Routines { try await hath.routines(agentId: agentId) }

    /// Cancels a routine.
    func cancelRoutine(_ id: String) async throws { try await hath.cancelRoutine(id) }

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
            setWorking(agentId, true)
            liveCounts[agentId] = WakeCounts.none
            wakeChanges[agentId, default: 0] += 1
            await refresh()
        case .wakeActivity(let agentId, _, let counts):
            liveCounts[agentId] = counts
        case .wakeEnded(let agentId, _, let outcome):
            setWorking(agentId, false)
            liveCounts[agentId] = nil
            wakeChanges[agentId, default: 0] += 1
            if outcome == .failed { wakeFailure = WakeFailure(agentId: agentId) }
            await refresh()
        case .schedulesChanged:
            scheduleChanges += 1
        case .threadRead, .routerStarted, .routerFinished, .routerFailed, .unhandled:
            break
        }
    }

    private func setWorking(_ agentId: String, _ working: Bool) {
        guard var agent = agents[agentId] else { return }
        agent.running = AgentRecord.Running(working: working, waitingOn: agent.running.waitingOn, job: agent.running.job)
        agents[agentId] = agent
    }
}
