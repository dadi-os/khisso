import SwiftUI

/// What makes the Planner read everything again: a change in Yaad, or a retry.
private struct PlannerReload: Hashable {
    let change: Int
    let retry: Int
}

/// PlannerPage is the Planner: one page for one day. The bar holds the month and three buttons (the month view, Someday,
/// the day's tasks); under it the week rail, then the day's all-day plans pinned, then the timeline, the only thing that
/// scrolls. Swiping the rail moves a week, swiping the timeline a day. Arriving shows now; a tap on the Planner tab goes to
/// today and to now. Plans and tasks are read-only here: the owner ticks a task, says whether he attended a plan, and messages
/// the agent that keeps either.
struct PlannerPage: View {
    /// False while dadi is out of reach: the page shows the last answer.
    let online: Bool

    @State private var model: PlannerModel
    /// Bumped to glide the timeline to now.
    @State private var scrollNow = 0
    /// Where the day pager is mid-swipe, which the all-day strip follows.
    @State private var pager = DayPagerTrack()
    /// Bumped to read Yaad again after a failed read.
    @State private var retries = 0
    @Environment(PlannerStore.self) private var planner
    @Environment(TabReselect.self) private var reselect
    @Environment(\.scenePhase) private var phase

    /// - Parameters:
    ///   - undo: the ledger a tick and an answer are recorded in, for a shake to take back.
    ///   - clock: the Planner's clock; a scene passes one at a fixed time.
    ///   - message: opens the thread of the agent with this id, with the text ready in its composer when given.
    ///   - reachable: whether an agent can still be messaged.
    ///   - nameOf: an agent's name for display.
    init(store: PlannerStore, undo: UndoLedger, online: Bool, clock: PlannerClock = PlannerClock(), message: @escaping (String, String?) -> Void, reachable: @escaping (String) -> Bool, nameOf: @escaping (String) -> String) {
        self.online = online
        let actions = PlannerActions(store: store, undo: undo, clock: clock, message: message, reachable: reachable, nameOf: nameOf)
        _model = State(initialValue: PlannerModel(store: store, actions: actions))
    }

    /// The page over a model made elsewhere, which a scene drives.
    init(model: PlannerModel, online: Bool) {
        self.online = online
        _model = State(initialValue: model)
    }

    var body: some View {
        let day = model.shown
        let actions = model.actions
        VStack(spacing: 0) {
            top(day)
            DayTimeline(model: model, online: online, scrollNow: scrollNow, pager: pager) { retries += 1 }
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x3)
                        Color.black
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
        }
        .pinnedLeadingTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { actions.sheet = .goTo } label: { Label("Month", systemImage: "calendar") }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button { actions.sheet = .someday } label: { Label("Someday", systemImage: "tray") }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) { TasksButton(day: day, failed: model.tasksError != nil) { actions.sheet = .due } }
            }
            .sheet(item: Binding(get: { actions.sheet }, set: { actions.sheet = $0 })) { sheet in
                switch sheet {
                case .due: DuePopover(model: model, online: online)
                case .goTo: GoToDate(model: model)
                case .someday: SomedaySheet(actions: actions, online: online)
                case .more: PinnedMore(model: model)
                case .plan(let plan): PlanSheet(plan: plan, actions: actions)
                case .task(let task): PlanTaskSheet(task: task, actions: actions)
                }
            }
            .task { await model.clock.run() }
            .task(id: PlannerReload(change: planner.changes, retry: retries)) { await model.reload() }
            .task(id: model.day) { await model.loadDay() }
            .onChange(of: phase) { _, phase in
                if phase == .active { model.clock.tick() }
            }
            .onChange(of: reselect.tick) {
                guard reselect.tab == .planner else { return }
                actions.sheet = nil
                model.showToday()
                scrollNow += 1
            }
            .sensoryFeedback(.pick, trigger: model.day)
    }

    /// The shown day's month, with its year when that is not this one.
    private var title: String {
        let calendar = model.clock.calendar
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        let sameYear = calendar.component(.year, from: model.day) == calendar.component(.year, from: model.clock.today)
        return model.day.formatted(sameYear ? style.month(.wide) : style.month(.wide).year())
    }

    /// What stays above the hours: the rail, the pinned plans, and a line when what shows is old or a write failed.
    private func top(_ day: PlannerDay) -> some View {
        VStack(spacing: 0) {
            WeekRail(model: model, pager: pager)
            PinnedPager(model: model, pager: pager)
            if model.loaded {
                FeedBanner(online: online, error: model.plansError, readAt: model.readAt).padding(.horizontal, Spacing.x4).padding(.top, Spacing.x2)
            }
            if let failure = model.actions.answerFailure {
                ProblemLabel(failure).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Spacing.x5).padding(.top, Spacing.x2)
            }
        }
        .padding(.bottom, Spacing.x2)
        .fixedSize(horizontal: false, vertical: true)
        .dadiAnimation(Motion.settle, value: day.pinned.map(\.id))
    }
}

/// The bar's Tasks button: the checklist symbol, in the late ink while a task of the shown day is past due, and a warning
/// when the day's tasks did not load.
private struct TasksButton: View {
    let day: PlannerDay
    /// The day's tasks did not load.
    let failed: Bool
    let open: () -> Void

    var body: some View {
        let warn = failed && !day.tasksRead
        let late = day.left > 0 && day.hasPastDue
        Button(action: open) {
            Image(systemName: warn ? "exclamationmark.triangle" : "checklist").foregroundStyle(late ? Color.lateInk : .primary)
        }
        .accessibilityLabel(warn ? "Tasks, couldn’t load" : late ? "Tasks, some past due" : "Tasks")
    }
}
