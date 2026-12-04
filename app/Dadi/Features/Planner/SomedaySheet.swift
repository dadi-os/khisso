import SwiftUI

/// How many things wait in Someday: the open tasks with no close and the plans with a start but no end.
enum SomedayCount {
    /// The count of things waiting in Someday inside the look-ahead window.
    static func of(_ planner: PlannerStore, calendar: Calendar = .current) async throws -> Int {
        let today = calendar.startOfDay(for: .now)
        guard let end = calendar.date(byAdding: .day, value: SomedaySheet.lookAheadDays, to: today) else { return 0 }
        async let tasks = planner.somedayTasks()
        async let plans = planner.plans(from: today, to: end)
        return try await tasks.count + PlanFilter.loose(plans).count
    }
}

/// Someday as a grouped list in a full-page popover, opened from the Checklist and closed with a swipe down (in landscape the list on the left and the days as a grid of tiles on the right): Tasks as quiet rows (ring, title, keeper and "Checked 3d ago"), repeated
/// titles folded into one counted expandable row, loose plans in their own section, and a strip of the next seven days at the
/// foot. A task is given a day by asking the agent that keeps it: drop its row on a tile, or tap its Schedule then a tile, and
/// `SomedayAsks` sends that agent `Please schedule "…" for Fri, Nov 27.` as Ankur. Tapping the ring ticks it with an Undo.
struct SomedaySheet: View {
    @Environment(PlannerStore.self) private var planner
    @Environment(SomedayAsks.self) private var asks
    @Environment(Notices.self) private var notices
    @Environment(AgentsStore.self) private var agentRoster
    let actions: PlannerActions
    /// False while dadi is out of reach: what is shown is the last answer and no ask can be sent.
    let online: Bool

    @State private var model: SomedayModel
    @Environment(\.landscape) private var landscape

    /// - Parameter model: what the sheet holds between reads; a scene passes one already armed.
    init(actions: PlannerActions, online: Bool, model: SomedayModel = SomedayModel()) {
        self.actions = actions
        self.online = online
        _model = State(initialValue: model)
    }

    /// How far ahead the loose plans are looked for.
    nonisolated static let lookAheadDays = 60

    /// The plan or task opened over the list.
    @State private var detail: PlannerDetail?

    var body: some View {
        NavigationStack {
            content(now: actions.clock.now)
            .refreshable { await model.load(planner, ticker: actions.ticker) }
            .navigationTitle("Someday")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search by title or keeper")
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .containerBackground(.clear, for: .navigation)
        }
        .task(id: planner.changes) { await model.load(planner, ticker: actions.ticker) }
        .sensoryFeedback(.pick, trigger: model.armed)
        .sensoryFeedback(.done, trigger: asks.sent)
        .sensoryFeedback(.fail, trigger: asks.failed)
        .sensoryFeedback(.done, trigger: actions.ticker.ticks)
        .plannerDetail($detail, actions: actions)
        .pagePopoverPresentation()
    }

    private func keeper(_ owner: String) -> String? {
        PlanOwner.keptBy(owner).map { actions.name(of: $0) }
    }

    private func content(now: Date) -> some View {
        let tasks = model.shownTasks(keeper: { keeper($0.owner) }, isDone: actions.ticker.isDone)
        let plans = model.shownPlans(keeper: { keeper($0.owner) })
        let total = model.tasks.count + model.plans.count
        let armed = model.armed.flatMap { id in model.tasks.first { $0.id == id } }
        let scroller = scrolling(tasks: tasks, plans: plans, now: now)
        let dock = SomedayDock(days: SomedayBoard.days(from: now), now: now, armedTitle: armed?.title, enabled: online, grid: landscape, pick: { day in
            if let armed { schedule(armed, on: day) }
        }, drop: { id, day in
            guard let task = model.tasks.first(where: { $0.id == id }) else { return false }
            return schedule(task, on: day)
        })
        return Group {
            if landscape {
                HStack(spacing: 0) {
                    scroller
                    Rectangle().fill(.rule).frame(width: 1)
                    if total > 0 { ScrollView { dock }.frame(width: 320) }
                }
            } else {
                VStack(spacing: 0) {
                    scroller
                    if total > 0 { dock }
                }
            }
        }
    }

    private func scrolling(tasks: [PlanTask], plans: [Plan], now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SheetLayout.inner) {
                if !online, let readAt = model.readAt { StaleBanner(since: readAt) }
                if let problem = asks.problem { ProblemLabel(problem) }
                list(tasks: tasks, plans: plans, now: now)
            }
            .padding(.horizontal, SheetLayout.inset)
            .padding(.bottom, SheetLayout.inset)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private func list(tasks: [PlanTask], plans: [Plan], now: Date) -> some View {
        switch model.phase {
        case .loading:
            SkeletonRows(count: 6, height: 56)
        case .failed(let message) where !model.loaded:
            ErrorCard(service: "Yaad", status: nil, message: message) { Task { await model.load(planner, ticker: actions.ticker) } }
        case .failed(let message):
            ProblemLabel(message)
            sections(tasks: tasks, plans: plans, now: now)
        case .empty where !online:
            ContentUnavailableView("dadi is unreachable", systemImage: "wifi.slash", description: Text("Someday will load when dadi answers again."))
        case .empty:
            ContentUnavailableView("Nothing someday", systemImage: "tray", description: Text("Things with no time yet appear here."))
        case .ready:
            sections(tasks: tasks, plans: plans, now: now)
        }
    }

    @ViewBuilder
    private func sections(tasks: [PlanTask], plans: [Plan], now: Date) -> some View {
        if tasks.isEmpty && plans.isEmpty {
            ContentUnavailableView.search(text: model.query)
        }
        if !tasks.isEmpty {
            InsetCard(title: "Tasks", count: "\(tasks.count)") {
                ForEach(TaskLogic.groupByTitle(tasks)) { group in
                    grouped(group, prefix: "t") { task in taskRow(task, now: now) }
                }
            }
        }
        if !plans.isEmpty {
            InsetCard(title: "Plans", count: "\(plans.count)") {
                ForEach(TaskLogic.groupByTitle(plans)) { group in
                    grouped(group, prefix: "p") { plan in planRow(plan) }
                }
            }
        }
    }

    @ViewBuilder
    private func grouped<T: Titled & Identifiable>(_ group: TitleGroup<T>, prefix: String, @ViewBuilder row: @escaping (T) -> some View) -> some View {
        if group.items.count == 1 {
            row(group.items[0])
        } else {
            let key = "\(prefix):\(group.id)"
            Expandable(isOpen: Binding(get: { model.open.contains(key) }, set: { if $0 { model.open.insert(key) } else { model.open.remove(key) } }), look: .row) {
                Text(group.label)
            } trailing: {
                Text("×\(group.items.count)")
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(group.items) { item in row(item) }
                }
            }
        }
    }

    private func taskRow(_ task: PlanTask, now: Date) -> some View {
        let meta = [keeper(task.owner), TaskLogic.checkedAgo(task, now: now)].compactMap { $0 }.joined(separator: " · ")
        return SomedayRow(
            title: task.title,
            meta: meta,
            keeper: PlanOwner.keptBy(task.owner).map { (actions.name(of: $0), agentRoster.icon(of: $0)) },
            asked: asks.pending(for: task.id, at: now)?.text,
            struck: actions.ticker.isDone(task),
            armed: model.armed == task.id,
            dragging: task.id,
            tick: { tick(task) },
            schedule: { model.armed = model.armed == task.id ? nil : task.id },
            open: { detail = .task(task) }
        )
        .transition(.opacity)
    }

    private func planRow(_ plan: Plan) -> some View {
        let when = "\(plan.startAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(Phrase.clock(plan.startAt))"
        return SomedayRow(title: plan.title, meta: [when, keeper(plan.owner)].compactMap { $0 }.joined(separator: " · "), keeper: PlanOwner.keptBy(plan.owner).map { (actions.name(of: $0), agentRoster.icon(of: $0)) }, open: { detail = .plan(plan) })
    }

    /// Asks the keeper of `task` to schedule it on `day`; a task nobody keeps says so instead. True when an ask was made.
    @discardableResult
    private func schedule(_ task: PlanTask, on day: Date) -> Bool {
        model.armed = nil
        guard let agent = actions.agent(for: task.owner) else {
            notices.post(Notice(key: "someday-nobody", title: "No agent keeps this task", detail: task.title, symbol: "person.slash"))
            return false
        }
        Task { await asks.ask(task: task.id, title: task.title, agentId: agent, agentName: actions.name(of: agent), day: day) }
        return true
    }

    /// Ticks the task: struck through for 700 ms, then its row collapses, with an Undo notice that brings it back.
    private func tick(_ task: PlanTask) {
        actions.ticker.tick(id: task.id, title: task.title, done: true)
        notices.post(Notice(key: "someday-done-\(task.id)", title: "Checked off", detail: task.title, symbol: "checkmark.circle.fill", action: NoticeAction(title: "Undo") {
            actions.ticker.tick(id: task.id, title: task.title, done: false)
            withAnimation(Motion.exit) { model.restore(task.id) }
        }))
        Task {
            do { try await Task.sleep(for: SomedayModel.strike) } catch { return }
            guard actions.ticker.isDone(task) else { return }
            withAnimation(Motion.exit) { model.finish(task.id) }
        }
    }
}
