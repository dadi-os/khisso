import SwiftUI

/// What opens from an agent's name above its thread, as Thaali's agent popover: the header (orb and name; held, it offers
/// Stop Agent while there is something to stop), a small card of static facts, then cards for its helper tasks, routines and reminders, wakes and
/// charter. One scroll view over a plain stack on the app's own field, with no bar and no Done: the grabber, a swipe down, a tap
/// outside at the medium detent or the VoiceOver escape closes it.
///
/// It presents at once from what the stores and ``AgentSheetCache`` already hold and reads again behind that: the routines when
/// Hath's stream reconnects or reports them changing, the helper tasks when Nas reports a change (at most every few seconds),
/// the wakes as ``WakeTimeline`` reads them. Only the header and facts follow the roster's live updates; the cards below are
/// rebuilt only when their own inputs change.
struct AgentSheet: View {
    let agentId: String
    /// How many agent sheets are stacked under this one (0 for the first).
    var depth = 0
    /// Shows another agent in place of this sheet; what a sheet at the stack's limit does with a link to another agent.
    let selectAgent: (String) -> Void
    /// Closes the sheets and opens an agent's thread (the routines card's message link).
    let openThread: (String) -> Void

    /// An agent sheet stacked over this one.
    struct Stacked: Identifiable {
        let id: String
    }

    /// How many agent sheets may stand on one another; a link from the top one then replaces it.
    static let stackLimit = 3

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(SystemStore.self) private var system
    @State private var routines: Routines?
    @State private var routinesError: String?
    @State private var confirming = false
    @State private var tasks: [NasTask]?
    @State private var hostError: String?
    /// When the helper tasks were last read, which paces the next read.
    @State private var tasksReadAt: Date?
    @State private var stop = StopState()
    /// The routine or reminder whose popover is open.
    @State private var schedule: RoutineSheet.Item?
    /// The agent whose sheet rises over this one.
    @State private var stacked: Stacked?

    /// The least time between two reads of the helper tasks while Nas keeps reporting changes.
    static let tasksPace: TimeInterval = 4

    init(agentId: String, depth: Int = 0, selectAgent: @escaping (String) -> Void, openThread: @escaping (String) -> Void) {
        self.agentId = agentId
        self.depth = depth
        self.selectAgent = selectAgent
        self.openThread = openThread
        _routines = State(initialValue: AgentSheetCache.shared.routines[agentId])
    }

    /// What makes the routines read again.
    private struct RoutinesKey: Hashable {
        let connections: Int
        let scheduleChanges: Int
    }

    private var feed: RoutinesSection.Feed {
        if let routines { return .ready(routines) }
        if let routinesError { return .failed("Couldn't load routines: \(routinesError)") }
        return .loading
    }

    var body: some View {
        ScrollView {
            if let agent = agents.agents[agentId] {
                content(agent, names: agents.agents.mapValues(\.name))
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 240)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .popoverPresentation()
        .task(id: RoutinesKey(connections: threads.connections, scheduleChanges: agents.scheduleChanges)) { await loadRoutines() }
        .task(id: system.changes) { await paceTasks() }
        .sheet(item: $schedule) { item in
            RoutineSheet(item: current(item), agentName: agents.agents[agentId]?.name ?? agentId, wakes: AgentSheetCache.shared.wakes[agentId]?.wakes ?? []) {
                if case .routine = item { try await cancelRoutine(item.id) } else { try await cancelReminder(item.id) }
            }
            .popoverPresentation()
        }
        .sheet(item: $stacked) { next in
            AgentSheet(agentId: next.id, depth: depth + 1, selectAgent: { stacked = Stacked(id: $0) }, openThread: openThread)
                .id(next.id)
        }
        .stopDialog($confirming) { Task { await stopAgent() } }
        .sensoryFeedback(.caution, trigger: stop.pending)
        .boxLinks()
    }

    private func content(_ agent: AgentRecord, names: [String: String]) -> some View {
        let nameOf = { (id: String) in names[id] ?? id }
        let owned = tasks ?? system.tasks.filter { $0.owner == agentId }
        let stoppable = agent.presence.state == .working || (agent.running.job != nil && agent.running.job?.stopped == nil)
        return VStack(alignment: .leading, spacing: Spacing.x3) {
            AgentHero(name: agent.name, icon: agent.icon, stop: stoppable && !stop.pending ? { confirming = true } : nil)
            TimelineView(.everyMinute) { context in
                let facts = AgentFacts.facts(agent, parent: agent.parentAgentId.map { (id: $0, name: nameOf($0)) }, now: context.date)
                PopoverCard {
                    ForEach(facts) { fact in
                        factRow(fact)
                        if fact.id != facts.last?.id { Hairline() }
                    }
                }
            }
            if stop.pending { ProgressView("Stopping…").controlSize(.small).frame(maxWidth: .infinity) }
            StopConfirm(stop: stop)
            if !HelperTasks.shown(owned).isEmpty {
                HelperTasks(owner: agent.name, tasks: owned) { await loadHost() }
            }
            if let hostError { ProblemLabel("Couldn't read the agent's tasks: \(hostError)") }
            RoutinesSection(feed: feed, open: { schedule = $0 }, message: { openThread(agentId) }, now: .now)
            WakeTimeline(agentId: agentId, names: names, selectAgent: open, refresh: .init(connections: threads.connections, wakeChanges: agents.wakeChanges[agentId, default: 0], live: agents.wakeLive[agentId, default: 0]), routines: routines, thought: agents.thoughts[agentId])
                .equatable()
            CharterRow(agentId: agentId, charter: agent.systemPrompt)
                .equatable()
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.top, Spacing.x6)
        .padding(.bottom, Spacing.x6)
        .popoverContent()
    }

    private func loadRoutines() async {
        do {
            let read = try await agents.routines(agentId: agentId)
            routines = read
            routinesError = nil
            AgentSheetCache.shared.routines[agentId] = read
        } catch is CancellationError {
            return
        } catch {
            routinesError = error.localizedDescription
        }
    }

    /// One fact of the card; Reports to is a button across the whole row that raises the parent's sheet.
    @ViewBuilder
    private func factRow(_ fact: AgentFact) -> some View {
        let row = PopoverFact(label: fact.label) {
            if fact.agentId != nil {
                Text(fact.value).fontWeight(.semibold).foregroundStyle(.sageDeep)
            } else {
                Text(fact.value).spokenAges(fact.value)
            }
        }
        .padding(.vertical, Spacing.x2)
        .frame(minHeight: 44)
        if let id = fact.agentId {
            Button { open(id) } label: { row.contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityHint("Shows \(fact.value)")
                .accessibilityIdentifier("reports-to")
        } else {
            row
        }
    }

    /// Opens another agent's sheet: risen over this one, with the system's slide up (a swipe down returns here), or, at the
    /// stack's limit, in place of this one.
    private func open(_ id: String) {
        if depth + 1 < Self.stackLimit { stacked = Stacked(id: id) } else { selectAgent(id) }
    }

    /// `item` as the routines last read hold it, so an open popover follows the sheet's refresh.
    private func current(_ item: RoutineSheet.Item) -> RoutineSheet.Item {
        switch item {
        case .routine(let routine): routines?.routines.first { $0.id == routine.id }.map { .routine($0) } ?? item
        case .reminder(let reminder): routines?.reminders.first { $0.id == reminder.id }.map { .reminder($0) } ?? item
        }
    }

    private func cancelRoutine(_ id: String) async throws {
        try await agents.cancelRoutine(id)
        await loadRoutines()
    }

    private func cancelReminder(_ id: String) async throws {
        try await agents.cancelReminder(id)
        await loadRoutines()
    }

    /// Stops the agent's run and job, then reads the roster and its helper tasks again.
    private func stopAgent() async {
        stop = StopState(pending: true)
        do {
            stop = StopState(result: try await agents.stop(agentId: agentId))
        } catch {
            stop = StopState(error: error.localizedDescription)
        }
        await agents.refresh()
        await loadHost()
    }

    /// Reads the helper tasks now, or, when they were read less than `tasksPace` ago, once that time is up; a newer change
    /// cancels the wait and starts its own, so a stream of changes reads at most once per pace.
    private func paceTasks() async {
        if let tasksReadAt {
            let wait = Self.tasksPace - Date.now.timeIntervalSince(tasksReadAt)
            if wait > 0 {
                try? await Task.sleep(for: .seconds(wait))
                if Task.isCancelled { return }
            }
        }
        await loadHost()
    }

    /// Reads the helper tasks this agent owns, newest activity first.
    private func loadHost() async {
        do {
            tasks = try await system.fetchTasks().filter { $0.owner == agentId }.sorted { $0.lastActivity > $1.lastActivity }
            hostError = nil
        } catch is CancellationError {
            return
        } catch {
            hostError = error.localizedDescription
        }
        tasksReadAt = .now
    }
}
