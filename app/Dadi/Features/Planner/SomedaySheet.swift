import SwiftUI

/// SomedaySheet is Someday: what has no time yet, as a full-page popover opened from the Planner's bar and closed with a
/// swipe down. Its list is the Tasks popover's: a Tasks card of rows (ring, title, the keeper's avatar, name and "Checked 3d
/// ago"), repeated titles folded into one counted row that opens, and the loose plans in a card of their own; the search
/// field sits at the foot, within the thumb's reach, and rides the keyboard with the composer's gap. A task is given a day by
/// asking the agent that keeps it: hold its row and choose a day under Schedule, or open it and pick one, and `SomedayAsks`
/// sends that agent `Please schedule "…" for Fri, Nov 27.` as Ankur. The ring, or a swipe right, ticks a task, whose
/// ring takes the tick back, and a shake takes it back.
struct SomedaySheet: View {
    @Environment(PlannerStore.self) private var planner
    @Environment(SomedayAsks.self) private var asks
    @Environment(AgentsStore.self) private var agentRoster
    @Environment(\.openURL) private var openURL
    let actions: PlannerActions
    /// False while dadi is out of reach: what is shown is the last answer.
    let online: Bool

    @State private var model: SomedayModel
    /// The plan or task opened over the list.
    @State private var detail: PlannerDetail?
    @FocusState private var searching: Bool

    /// - Parameter model: what the sheet holds between reads; a scene passes its own.
    init(actions: PlannerActions, online: Bool, model: SomedayModel = SomedayModel()) {
        self.actions = actions
        self.online = online
        _model = State(initialValue: model)
    }

    /// How far ahead the loose plans are looked for.
    nonisolated static let lookAheadDays = 60

    var body: some View {
        let now = actions.clock.now
        let tasks = model.shownTasks(keeper: { keeper($0.owner) }, isDone: actions.ticker.isDone)
        let plans = model.shownPlans(keeper: { keeper($0.owner) })
        VStack(spacing: 0) {
            VStack(spacing: Spacing.x3) {
                PopoverHeader(symbol: "tray", title: "Someday")
                if let problem = asks.problem { ProblemLabel(problem).frame(maxWidth: .infinity, alignment: .leading) }
                if let failure = actions.ticker.failure { ProblemLabel("Couldn’t update the task: \(failure.title): \(failure.message)").frame(maxWidth: .infinity, alignment: .leading) }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.bottom, Spacing.x1)
            List {
                if !online, let readAt = model.readAt { StaleBanner(since: readAt).plannerNote() }
                rows(tasks: tasks, plans: plans, now: now)
            }
            .plannerList()
            .scrollDismissesKeyboard(.interactively)
            .opacity(online ? 1 : 0.6)
            .dadiAnimation(Motion.exit, value: tasks.map(\.id))
            .refreshable { await model.load(planner, ticker: actions.ticker) }
        }
        .padding(.top, Spacing.x6)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.loaded, !(model.tasks.isEmpty && model.plans.isEmpty) { search }
        }
        .task(id: planner.changes) { await model.load(planner, ticker: actions.ticker) }
        .sensoryFeedback(.done, trigger: asks.sent)
        .sensoryFeedback(.fail, trigger: asks.failed)
        .sensoryFeedback(.done, trigger: actions.ticker.ticks)
        .plannerDetail($detail, actions: actions)
        .pagePopoverPresentation()
    }

    /// The search field at the foot: a glass capsule that rides the keyboard with the composer's gap above it.
    private var search: some View {
        HStack(spacing: Spacing.x2) {
            Image(systemName: "magnifyingglass").foregroundStyle(.inkMuted).accessibilityHidden(true)
            TextField("Search by title or keeper", text: $model.query)
                .focused($searching)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !model.query.isEmpty {
                Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.inkFaint) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
            }
        }
        .font(.body)
        .padding(.horizontal, Spacing.x4)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Spacing.x5)
        .padding(.top, Spacing.x2)
        .padding(.bottom, searching ? ComposerPlacement.keyboardGap : Spacing.x2)
    }

    private func keeper(_ owner: String) -> String? {
        PlanOwner.keptBy(owner).map { actions.name(of: $0) }
    }

    @ViewBuilder
    private func rows(tasks: [PlanTask], plans: [Plan], now: Date) -> some View {
        switch model.phase {
        case .loading:
            SkeletonRows(count: 6, height: 56).plannerNote()
        case .failed(let message) where !model.loaded:
            ErrorCard(service: "Yaad", status: nil, message: message) { Task { await model.load(planner, ticker: actions.ticker) } }.plannerNote()
        case .failed(let message):
            ProblemLabel(message).plannerNote()
            sections(tasks: tasks, plans: plans, now: now)
        case .empty where !online:
            ContentUnavailableView("dadi is unreachable", systemImage: "wifi.slash", description: Text("Someday will load when dadi answers again.")).plannerNote()
        case .empty:
            ContentUnavailableView("Nothing someday", systemImage: "tray", description: Text("Things with no time yet appear here.")).plannerNote()
        case .ready:
            sections(tasks: tasks, plans: plans, now: now)
        }
    }

    @ViewBuilder
    private func sections(tasks: [PlanTask], plans: [Plan], now: Date) -> some View {
        if tasks.isEmpty && plans.isEmpty {
            ContentUnavailableView.search(text: model.query).plannerNote()
        }
        if !tasks.isEmpty {
            Section {
                ForEach(TaskLogic.groupByTitle(tasks)) { group in
                    grouped(group, prefix: "t") { task in
                        taskRow(task, now: now).taskSwipes(task, done: actions.ticker.isDone(task), actions: actions) { tick(task) }
                    }
                }
            } header: {
                SectionHeader(title: "Tasks", count: "\(tasks.count)", compact: true)
            }
        }
        if !plans.isEmpty {
            Section {
                ForEach(TaskLogic.groupByTitle(plans)) { group in
                    grouped(group, prefix: "p") { plan in planRow(plan) }
                }
            } header: {
                SectionHeader(title: "Plans", count: "\(plans.count)", compact: true)
            }
        }
    }

    /// One title's rows: the row itself, or a counted row that opens onto the things sharing the title.
    @ViewBuilder
    private func grouped<T: Titled & Identifiable>(_ group: TitleGroup<T>, prefix: String, @ViewBuilder row: @escaping (T) -> some View) -> some View {
        if group.items.count == 1 {
            row(group.items[0]).plannerRow().transition(.opacity)
        } else {
            let key = "\(prefix):\(group.id)"
            Expandable(isOpen: Binding(get: { model.open.contains(key) }, set: { if $0 { model.open.insert(key) } else { model.open.remove(key) } }), look: .row) {
                Text(group.label).font(.callout.weight(.medium)).foregroundStyle(.ink)
            } trailing: {
                Text("×\(group.items.count)")
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(group.items) { item in row(item).padding(.horizontal, -Spacing.x4) }
                }
            }
            .listRowBackground(Rectangle().fill(.thinMaterial))
        }
    }

    private func taskRow(_ task: PlanTask, now: Date) -> some View {
        let done = actions.ticker.isDone(task)
        let meta = [keeper(task.owner), TaskLogic.checkedAgo(task, now: now)].compactMap { $0 }.joined(separator: " · ")
        let menu = TaskMenu.sections(task, done: done, on: nil, actions: actions) { actions.schedule(task, on: $0, asks: asks) } open: { picking in
            actions.pickingDay = picking ? task.id : nil
            detail = .task(task)
        }
        return PlannerTaskRow(title: task.title, meta: meta, keeper: PlanOwner.keptBy(task.owner).map { agentRoster.icon(of: $0) }, asked: asks.pending(for: task.id, at: now)?.text, done: done, menu: menu) {
            tick(task)
        } open: {
            detail = .task(task)
        }
    }

    private func planRow(_ plan: Plan) -> some View {
        let when = "\(plan.startAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(Phrase.clock(plan.startAt))"
        let menu = PlanMenu.sections(plan, actions: actions, openURL: openURL) { detail = .plan($0) }
        return PlannerTaskRow(title: plan.title, meta: [when, keeper(plan.owner)].compactMap { $0 }.joined(separator: " · "), keeper: PlanOwner.keptBy(plan.owner).map { agentRoster.icon(of: $0) }, menu: menu) {
            detail = .plan(plan)
        }
    }

    /// Ticks the task: struck through for 700 ms, then its row collapses. The ring of a struck row takes the tick back.
    private func tick(_ task: PlanTask) {
        guard !actions.ticker.isDone(task) else { return }
        actions.tick(task, done: true) { [model] in
            withAnimation(Motion.exit) { model.restore(task.id) }
        } redone: {
            leave(task)
        }
        leave(task)
    }

    /// Takes a ticked task's row away once its strike has been seen.
    private func leave(_ task: PlanTask) {
        Task {
            do { try await Task.sleep(for: SomedayModel.strike) } catch { return }
            guard actions.ticker.isDone(task) else { return }
            withAnimation(Motion.exit) { model.finish(task.id) }
        }
    }
}
