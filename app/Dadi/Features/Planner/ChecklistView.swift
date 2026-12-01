import SwiftUI
import UIKit

/// What makes the checklist read again: another day, or a change in Yaad.
private struct ChecklistReload: Hashable {
    let day: String
    let change: Int
    let retry: Int
}

/// The Checklist: today's tasks as a page of its own, as Reminders lists them, with "n of m checked" and a system progress
/// bar, then Past due, Today and a folded Done; Someday is the bar's button. A swipe
/// right ticks a task, a swipe left messages the agent that keeps it, a tap opens its sheet, and a ticked row settles
/// into Done. A task with no close is Someday and appears only there.
struct ChecklistView: View {
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions
    /// False while dadi is out of reach: what shows is the last answer.
    let online: Bool

    @State private var tasks: [PlanTask] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var readAt: Date?
    @State private var retries = 0
    @State private var doneOpen = false
    @State private var settledAtLoad: Bool?

    private var day: Date { Calendar.current.startOfDay(for: .now) }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task(id: ChecklistReload(day: TaskLogic.key(day), change: planner.changes, retry: retries)) { await load() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Checklist")
    }

    private var groups: TaskGroups {
        TaskLogic.groups(actions.ticker.placed(tasks), on: day)
    }

    private var progress: (done: Int, total: Int) {
        TaskLogic.progress(TaskLogic.groups(actions.ticker.shown(tasks), on: day))
    }

    private var header: some View {
        let (done, total) = progress
        let complete = total > 0 && done == total
        return VStack(spacing: Spacing.x2) {
            HStack(spacing: Spacing.x2) {
                if loaded, total > 0 {
                    if complete {
                        HStack(spacing: Spacing.x2) {
                            Completion(settled: settledAtLoad ?? false)
                            Text("All done").font(.subheadline.weight(.semibold)).foregroundStyle(.sageDeep)
                        }
                        .transition(.opacity)
                    } else {
                        Text("\(done) of \(total) checked")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.inkMuted)
                            .contentTransition(.numericText())
                    }
                }
                Spacer()
            }
            ProgressView(value: Double(done), total: Double(max(total, 1)))
                .tint(complete ? Color.sageDeep : .sage)
                .accessibilityElement(children: .ignore)
            .accessibilityLabel("Progress")
            .accessibilityValue("\(done) of \(total) checked")
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.bottom, Spacing.x2)
        .animation(Motion.settle, value: done)
    }

    @ViewBuilder private var content: some View {
        if !loaded && error == nil {
            ChecklistSkeleton().padding(.horizontal, Spacing.x4).padding(.top, Spacing.x1).frame(maxHeight: .infinity, alignment: .top)
        } else if !loaded, let error {
            ErrorCard(service: "Yaad", status: nil, message: error) { retries += 1 }
                .padding(.horizontal, Spacing.x3)
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                list(now: context.date)
            }
        }
    }

    private func list(now: Date) -> some View {
        let groups = groups
        let (_, total) = progress
        let today = Calendar.current.isDateInToday(day)
        return List {
            FeedBanner(online: online, error: error, readAt: readAt)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            if total == 0 {
                ContentUnavailableView("Nothing to check off", systemImage: "checklist", description: Text("Tasks appear here as agents add them."))
                    .listRowBackground(Color.clear)
            }
            section(groups.pastDue, title: "Past due", late: true, now: now)
            section(groups.open, title: today ? "Today" : day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()), late: false, now: now)
            if !groups.done.isEmpty {
                Section {
                    Expandable(isOpen: $doneOpen, look: .row) {
                        Text("Done").font(.subheadline.weight(.semibold))
                    } trailing: {
                        Text("\(groups.done.count)")
                    } content: {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(groups.done) { task in
                                ChecklistRow(task: task, done: actions.ticker.isDone(task), now: now) {
                                    actions.ticker.tick(id: task.id, title: task.title, done: !actions.ticker.isDone(task))
                                } open: { actions.sheet = .task(task) }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .opacity(online ? 1 : 0.6)
        .animation(Motion.exit, value: groups)
        .refreshable { await load() }
    }

    /// A group of tasks as an inset card under its title and count; nothing when the group is empty.
    @ViewBuilder
    private func section(_ tasks: [PlanTask], title: String, late: Bool, now: Date) -> some View {
        if !tasks.isEmpty {
            Section {
                ForEach(tasks) { taskRow($0, now: now).transition(.opacity) }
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

    private func taskRow(_ task: PlanTask, now: Date) -> some View {
        let done = actions.ticker.isDone(task)
        let agent = actions.agent(for: task.owner)
        return ChecklistRow(task: task, done: done, now: now) {
            actions.ticker.tick(id: task.id, title: task.title, done: !done)
        } open: {
            actions.sheet = .task(task)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { actions.ticker.tick(id: task.id, title: task.title, done: !done) } label: {
                Label(done ? "Take back" : "Check off", systemImage: done ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(.sageDeep)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if agent != nil {
                Button { actions.messageOwner(task.owner) } label: { Label("Message agent", systemImage: "bubble.left") }
                    .tint(.tide)
            }
        }
        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
        .contextMenu {
            Button { actions.ticker.tick(id: task.id, title: task.title, done: !done) } label: {
                Label(done ? "Take back" : "Check off", systemImage: done ? "arrow.uturn.backward" : "checkmark.circle")
            }
            if agent != nil {
                Button { actions.messageOwner(task.owner) } label: { Label("Message agent", systemImage: "bubble.left") }
            }
            Button { UIPasteboard.general.string = task.title } label: { Label("Copy title", systemImage: "doc.on.doc") }
        }
    }

    private func load() async {
        let key = TaskLogic.key(day)
        do {
            async let dayTasks = planner.tasks(on: key)
            let fetched = try await dayTasks
            actions.ticker.settle()
            tasks = fetched
            error = nil
            readAt = .now
            if settledAtLoad == nil {
                let (done, total) = TaskLogic.progress(TaskLogic.groups(fetched, on: day))
                settledAtLoad = total > 0 && done == total
            }
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
        loaded = loaded || error == nil
    }
}
