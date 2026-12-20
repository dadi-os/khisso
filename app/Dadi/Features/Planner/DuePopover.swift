import SwiftUI

/// DuePopover is the Tasks popover: the shown day's checklist, opened from the bar's Tasks button at half the page (what is
/// past due comes first, so the half shows what matters most) and pulled up to the whole of it; a swipe down closes it. Its
/// header says "n of m checked" over a progress line; then Past due, the day's open tasks and a folded Done, each a card
/// present only when it has rows. A swipe right ticks a task, a swipe left messages the agent that keeps it, a tap opens
/// its popover, a hold lifts the row with its menu (TaskMenu), and a ticked row settles into Done. It reads the page's model.
struct DuePopover: View {
    let model: PlannerModel
    /// False while dadi is out of reach: what shows is the last answer.
    let online: Bool

    @Environment(SomedayAsks.self) private var asks
    @State private var doneOpen = false
    /// The task opened over the list.
    @State private var detail: PlannerDetail?

    private var actions: PlannerActions { model.actions }

    var body: some View {
        let day = model.shown
        VStack(spacing: 0) {
            header(day)
            content(day)
        }
        .padding(.top, Spacing.x6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .plannerDetail($detail, actions: actions)
        .sensoryFeedback(.done, trigger: actions.ticker.ticks)
        .sensoryFeedback(.done, trigger: asks.sent)
        .sensoryFeedback(.fail, trigger: asks.failed)
        .halfPopoverPresentation()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tasks")
    }

    /// "Tasks today", or "Tasks Fri, Dec 4".
    private func title(_ day: PlannerDay) -> String {
        day.isToday ? "Tasks today" : "Tasks \(day.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))"
    }

    private func header(_ day: PlannerDay) -> some View {
        let counted = day.tasksRead && day.total > 0
        let complete = counted && day.left == 0
        return VStack(spacing: Spacing.x3) {
            PopoverHeader(symbol: complete ? "checkmark.circle" : "checklist", title: title(day), description: !counted ? nil : complete ? "All done" : "\(day.done) of \(day.total) checked")
            if counted {
                ProgressView(value: Double(day.done), total: Double(day.total))
                    .tint(complete ? Color.sageDeep : .sage)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Progress")
                    .accessibilityValue("\(day.done) of \(day.total) checked")
            }
            if let failure = actions.ticker.failure {
                ProblemLabel("Couldn’t \(failure.done ? "check off" : "take back") \(failure.title): \(failure.message)")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let problem = asks.problem { ProblemLabel(problem).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.bottom, Spacing.x1)
        .dadiAnimation(Motion.settle, value: day.done)
    }

    @ViewBuilder
    private func content(_ day: PlannerDay) -> some View {
        if day.tasksRead {
            list(day)
        } else if let error = model.tasksError {
            ErrorCard(service: "Yaad", status: nil, message: error) { Task { await model.loadDay() } }
                .padding(.horizontal, Spacing.x5)
                .padding(.top, Spacing.x3)
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            ChecklistSkeleton().padding(.horizontal, Spacing.x5).padding(.top, Spacing.x3).frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func list(_ day: PlannerDay) -> some View {
        let groups = day.groups
        return List {
            if !online || model.tasksError != nil {
                FeedBanner(online: online, error: model.tasksError, readAt: model.readAt).plannerNote()
            }
            if day.total == 0 {
                ContentUnavailableView("Nothing to check off", systemImage: "checklist", description: Text("Tasks appear here as agents add them."))
                    .plannerNote()
            }
            section(groups.pastDue, title: "Past due", day: day)
            section(groups.open, title: day.isToday ? "Today" : day.day.formatted(.dateTime.weekday(.wide)), day: day)
            if !groups.done.isEmpty {
                Section {
                    Expandable(isOpen: $doneOpen, look: .row) {
                        Text("Done").font(.subheadline.weight(.semibold))
                    } trailing: {
                        Text("\(groups.done.count)").contentTransition(.numericText())
                    } content: {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(groups.done) { task in row(task, day: day).padding(.horizontal, -Spacing.x4) }
                        }
                    }
                    .listRowBackground(Rectangle().fill(.thinMaterial))
                }
            }
        }
        .plannerList()
        .opacity(online ? 1 : 0.6)
        .dadiAnimation(Motion.exit, value: groups)
        .refreshable { await model.reload() }
    }

    /// A group of tasks as a card under its title and count; nothing when the group is empty.
    @ViewBuilder
    private func section(_ tasks: [PlanTask], title: String, day: PlannerDay) -> some View {
        if !tasks.isEmpty {
            Section {
                ForEach(tasks) { task in
                    let done = actions.ticker.isDone(task)
                    row(task, day: day)
                        .plannerRow()
                        .taskSwipes(task, done: done, actions: actions) { actions.tick(task, done: !done) }
                        .transition(.opacity)
                }
            } header: {
                SectionHeader(title: title, count: "\(tasks.count)", compact: true)
            }
        }
    }

    private func row(_ task: PlanTask, day: PlannerDay) -> some View {
        let done = actions.ticker.isDone(task)
        let shown = task.marked(done: done)
        let menu = TaskMenu.sections(task, done: done, on: day.day, actions: actions) { actions.schedule(task, on: $0, asks: asks) } open: { picking in
            actions.pickingDay = picking ? task.id : nil
            detail = .task(task)
        }
        return PlannerTaskRow(title: task.title, meta: TaskLogic.meta(shown, now: day.now), urgent: TaskLogic.isUrgent(shown, now: day.now), asked: asks.pending(for: task.id, at: day.now)?.text, done: done, menu: menu) {
            actions.tick(task, done: !done)
        } open: {
            detail = .task(task)
        }
    }
}
