import SwiftUI

/// DuePopover is the Checklist for the shown day, as a full-page popover opened from the bar's Due button and closed with a
/// swipe down: "n of m checked" over a progress line, then Past due, the day's open tasks and a folded Done, each present only
/// when it has rows. A swipe right ticks a task, a swipe left messages the agent that keeps it, a tap opens its popover, a hold
/// lifts the row with its menu, and a ticked row settles into Done. Someday is its one button. It reads the page's model, so
/// its count is the bar button's.
struct DuePopover: View {
    let model: PlannerModel
    /// False while dadi is out of reach: what shows is the last answer.
    let online: Bool

    @Environment(PlannerStore.self) private var planner
    @State private var doneOpen = false
    /// Whether the list was already complete when it opened, so the completion mark does not bounce for it.
    @State private var settledAtOpen: Bool?
    /// How many things wait in Someday, on its button.
    @State private var somedayCount: Int?
    @State private var somedayShown = false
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
        .task(id: planner.changes) { somedayCount = try? await SomedayCount.of(planner) }
        .onAppear { if settledAtOpen == nil, day.tasksRead { settledAtOpen = day.total > 0 && day.left == 0 } }
        .sheet(isPresented: $somedayShown) { SomedaySheet(actions: actions, online: online) }
        .plannerDetail($detail, actions: actions)
        .sensoryFeedback(.done, trigger: actions.ticker.ticks)
        .pagePopoverPresentation()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Checklist")
    }

    /// "Due today", or "Due Fri, Dec 4".
    private func title(_ day: PlannerDay) -> String {
        day.isToday ? "Due today" : "Due \(day.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))"
    }

    private func header(_ day: PlannerDay) -> some View {
        let complete = day.total > 0 && day.left == 0
        return VStack(spacing: Spacing.x3) {
            PopoverHeader(symbol: "checklist", title: title(day))
            VStack(spacing: Spacing.x2) {
                HStack(spacing: Spacing.x2) {
                    if !day.tasksRead || day.total == 0 {
                        EmptyView()
                    } else if complete {
                        Completion(settled: settledAtOpen ?? false)
                        Text("All done").font(.subheadline.weight(.semibold)).foregroundStyle(.sageDeep)
                    } else {
                        Text("\(day.done) of \(day.total) checked")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.inkMuted)
                            .contentTransition(.numericText())
                    }
                    Spacer()
                    somedayButton
                }
                if day.tasksRead, day.total > 0 {
                    ProgressView(value: Double(day.done), total: Double(day.total))
                        .tint(complete ? Color.sageDeep : .sage)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Progress")
                        .accessibilityValue("\(day.done) of \(day.total) checked")
                }
            }
            if let failure = actions.ticker.failure {
                ProblemLabel("Couldn’t \(failure.done ? "check off" : "take back") \(failure.title): \(failure.message)")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.bottom, Spacing.x2)
        .dadiAnimation(Motion.settle, value: day.done)
    }

    @ViewBuilder
    private func content(_ day: PlannerDay) -> some View {
        if day.tasksRead {
            list(day)
        } else if let error = model.tasksError {
            ErrorCard(service: "Yaad", status: nil, message: error) { Task { await model.loadDay() } }
                .padding(.horizontal, Spacing.x5)
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            ChecklistSkeleton().padding(.horizontal, Spacing.x5).padding(.top, Spacing.x2).frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func list(_ day: PlannerDay) -> some View {
        let groups = day.groups
        let now = day.now
        return List {
            FeedBanner(online: online, error: model.tasksError, readAt: model.readAt)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            if day.total == 0 {
                ContentUnavailableView("Nothing to check off", systemImage: "checklist", description: Text("Tasks appear here as agents add them."))
                    .listRowBackground(Color.clear)
            }
            section(groups.pastDue, title: "Past due", late: true, now: now)
            section(groups.open, title: day.isToday ? "Today" : day.day.formatted(.dateTime.weekday(.wide)), late: false, now: now)
            if !groups.done.isEmpty {
                Section {
                    Expandable(isOpen: $doneOpen, look: .row) {
                        Text("Done").font(.subheadline.weight(.semibold))
                    } trailing: {
                        Text("\(groups.done.count)")
                    } content: {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(groups.done) { task in row(task, now: now) }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .opacity(online ? 1 : 0.6)
        .dadiAnimation(Motion.exit, value: groups)
        .refreshable { await model.reload() }
    }

    /// A group of tasks as an inset card under its title and count; nothing when the group is empty.
    @ViewBuilder
    private func section(_ tasks: [PlanTask], title: String, late: Bool, now: Date) -> some View {
        if !tasks.isEmpty {
            Section {
                ForEach(tasks) { task in
                    let done = actions.ticker.isDone(task)
                    row(task, now: now)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button { actions.tick(task, done: !done) } label: {
                                Label(done ? "Take back" : "Check off", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                            }
                            .tint(.sageDeep)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if actions.agent(for: task.owner) != nil {
                                Button { actions.messageOwner(task.owner) } label: { Label("Message agent", systemImage: "bubble.left") }
                                    .tint(.tide)
                            }
                        }
                        .transition(.opacity)
                }
            } header: {
                HStack(spacing: Spacing.x1) {
                    if late { Circle().fill(Color.lateDot).frame(width: 6, height: 6) }
                    Text(title)
                    Text("\(tasks.count)").foregroundStyle(.inkMuted)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(late ? Color.lateInk : .ink)
                .textCase(nil)
            }
        }
    }

    private func row(_ task: PlanTask, now: Date) -> some View {
        let done = actions.ticker.isDone(task)
        return ChecklistRow(task: task, done: done, now: now, menu: TaskMenu.sections(task, done: done, actions: actions)) {
            actions.tick(task, done: !done)
        } open: {
            detail = .task(task)
        }
    }

    /// Opens Someday, with how many things wait there.
    private var somedayButton: some View {
        Button { somedayShown = true } label: {
            HStack(spacing: Spacing.x2) {
                Label("Someday", systemImage: "tray").fontWeight(.semibold)
                if let somedayCount, somedayCount > 0 { Text("\(somedayCount)").monospacedDigit().foregroundStyle(.inkMuted) }
            }
            .font(.subheadline)
            .foregroundStyle(.ink)
        }
        .buttonStyle(.glass)
        .accessibilityLabel("Someday\(somedayCount.map { ", \($0)" } ?? "")")
    }
}
