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

/// Someday: "25 things with no time yet", as Tasks and Plans, identical titles grouped ("Gym training split ×12") in
/// the shared Expandable with their dates inside. A row names its keeper only when an agent keeps it and "checked 3d
/// ago" only from a day on.
struct SomedaySheet: View {
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions

    @State private var tasks: [PlanTask] = []
    @State private var plans: [Plan] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var open: Set<String> = []

    /// How far ahead the loose plans are looked for.
    nonisolated static let lookAheadDays = 60

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            content(now: context.date)
        }
        .task { await load() }
    }

    private func content(now: Date) -> some View {
        let openTasks = actions.ticker.placed(tasks).filter { !$0.done }
        let count = openTasks.count + plans.count
        return DetailSheet(title: "Someday", hasFacts: false, hasRail: false) {
            SituationLine(tone: .rest, text: loaded ? "\(count) \(count == 1 ? "thing" : "things") with no time yet" : "Loading")
        } facts: {
            EmptyView()
        } rail: {
            EmptyView()
        } sections: {
            if let error, !loaded {
                Text(error).font(.footnote).foregroundStyle(.danger)
            } else if loaded && count == 0 {
                EmptyState(title: "Nothing someday", detail: "Things with no time yet appear here.")
            }
            if !openTasks.isEmpty {
                InsetCard(title: "Tasks", count: "\(openTasks.count)") {
                    ForEach(TaskLogic.groupByTitle(openTasks)) { group in
                        grouped(group, prefix: "t") { task in taskRow(task, now: now) }
                    }
                }
            }
            if !plans.isEmpty {
                InsetCard(title: "Plans", count: "\(plans.count)") {
                    ForEach(TaskLogic.groupByTitle(plans)) { group in
                        grouped(group, prefix: "p") { plan in planRow(plan, now: now) }
                    }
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
            Expandable(isOpen: Binding(get: { open.contains(key) }, set: { if $0 { open.insert(key) } else { open.remove(key) } }), look: .row) {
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
        let keeper = PlanOwner.keptBy(task.owner)
        let meta = [keeper.map { actions.name(of: $0) }, TaskLogic.checkedAgo(task, now: now)].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: Spacing.x3) {
            Button { actions.ticker.tick(id: task.id, title: task.title, done: true) } label: { CheckCircle(done: actions.ticker.isDone(task)) }
                .buttonStyle(.plain)
                .accessibilityLabel("Check off \(task.title)")
            Button { actions.sheet = .task(task) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(task.title).font(.callout).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
                    if !meta.isEmpty { Text(meta).font(.caption).foregroundStyle(.inkMuted).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if actions.agent(for: task.owner) != nil {
                Button { actions.messageOwner(task.owner) } label: { Image(systemName: "bubble.left").font(.footnote).foregroundStyle(.inkMuted).frame(width: 36, height: 36) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Message agent")
            }
        }
        .frame(minHeight: 44)
    }

    private func planRow(_ plan: Plan, now: Date) -> some View {
        let keeper = PlanOwner.keptBy(plan.owner)
        let when = "\(plan.startAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(Phrase.clock(plan.startAt))"
        let meta = [when, keeper.map { actions.name(of: $0) }].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: Spacing.x3) {
            Button { actions.sheet = .plan(plan) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(plan.title).font(.callout).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
                    Text(meta).font(.caption).foregroundStyle(.inkMuted).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if actions.agent(for: plan.owner) != nil {
                Button { actions.messageOwner(plan.owner) } label: { Image(systemName: "bubble.left").font(.footnote).foregroundStyle(.inkMuted).frame(width: 36, height: 36) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Message agent")
            }
        }
        .frame(minHeight: 44)
        .padding(.leading, 2)
    }

    private func load() async {
        let today = Calendar.current.startOfDay(for: .now)
        guard let end = Calendar.current.date(byAdding: .day, value: Self.lookAheadDays, to: today) else { return }
        do {
            async let t = planner.somedayTasks()
            async let p = planner.plans(from: today, to: end)
            let (fetchedTasks, fetchedPlans) = try await (t, p)
            actions.ticker.settle()
            tasks = fetchedTasks
            plans = PlanFilter.loose(fetchedPlans)
            error = nil
            loaded = true
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }
}
