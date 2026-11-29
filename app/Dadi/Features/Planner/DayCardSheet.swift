import SwiftUI

/// A day's card over Month and Week in the shared detail anatomy: how far the day is, facts (plans, free time, tasks
/// closing), Open day, and every plan and task closing that day as a row with its status in words.
struct DayCardSheet: View {
    let day: Date
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions

    @State private var plans: [Plan] = []
    @State private var tasks: [PlanTask] = []
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
        .task { await load() }
    }

    /// How far `day` is from `now` in words: "Today", "Tomorrow", "Yesterday", "In 6 days", "12 days ago".
    static func relation(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default: return days > 0 ? "In \(days) days" : "\(-days) days ago"
        }
    }

    private func content(now: Date) -> some View {
        let shown = actions.shown(plans)
        let nextID = PlanTime.nextPlanID(shown, now: now)
        let closing = tasks.filter { $0.closesAt.map { Calendar.current.isDate($0, inSameDayAs: day) } == true }
        let closingShown = actions.ticker.shown(closing)
        let counted = shown.filter { !$0.declined }
        let free = PlanTime.freeBetween(shown, minimum: 30 * 60)
        let doneCount = closingShown.filter(\.done).count
        return DetailSheet(title: day.formatted(.dateTime.weekday(.wide).month(.wide).day()), hasFacts: loaded, hasRail: actions.openDay != nil, hasSections: error != nil && !loaded || loaded && !(shown.isEmpty && closing.isEmpty)) {
            SituationLine(tone: .rest, text: loaded ? Self.relation(day, now: now) : "Loading")
        } facts: {
            FactRow(label: "Plans", value: counted.isEmpty ? "None" : "\(counted.count) \(counted.count == 1 ? "plan" : "plans")")
            if free > 0 { FactRow(label: "Free time", value: Phrase.duration(free), hint: "between plans") }
            if !closing.isEmpty { FactRow(label: "Tasks closing", value: "\(closing.count)", hint: doneCount == 0 ? "none done yet" : "\(doneCount) done") }
        } rail: {
            ActionRail(items: [.action(title: "Open day", symbol: "calendar", emphasis: true) { actions.openDay?(day) }])
        } sections: {
            if !shown.isEmpty {
                InsetCard(title: "Plans", count: "\(shown.count)") {
                    ForEach(shown) { plan in
                        let state = PlanTime.state(plan, now: now, nextID: nextID)
                        Button { actions.sheet = .plan(plan) } label: {
                            row(title: plan.title, status: PlanTime.situation(plan, now: now, state: state), dot: plan.tone, muted: plan.declined || state == .past, dashed: plan.declined)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if !closing.isEmpty {
                InsetCard(title: "Tasks closing", count: "\(closing.count)") {
                    ForEach(closingShown) { task in
                        let status = PlanTime.taskStatus(task, now: now)
                        Button { actions.sheet = .task(task) } label: {
                            row(title: task.title, status: status.label, dot: status.tone == .late ? .lateDot : task.done ? .sageDeep : .inkFaint, muted: task.done, dashed: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let error, !loaded { Text(error).font(.footnote).foregroundStyle(.danger) }
        }
    }

    private func row(title: String, status: String, dot: Color, muted: Bool, dashed: Bool) -> some View {
        HStack(alignment: .top, spacing: Spacing.x2) {
            Circle().strokeBorder(dot, style: StrokeStyle(lineWidth: dashed ? 1.5 : 0, dash: [2, 2])).background(Circle().fill(dashed ? .clear : dot)).frame(width: 8, height: 8).padding(.top, Spacing.x1)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(muted ? Color.inkMuted : .ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(status).font(.caption).foregroundStyle(.inkMuted).lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 40, alignment: .top)
        .contentShape(.rect)
    }

    private func load() async {
        let start = Calendar.current.startOfDay(for: day)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return }
        do {
            async let p = planner.plans(from: start, to: end)
            async let t = planner.tasks(on: TaskLogic.key(start))
            let (fetchedPlans, fetchedTasks) = try await (p, t)
            plans = fetchedPlans.filter { PlanFilter.overlaps($0, day: start) }.sorted { $0.startAt < $1.startAt }
            tasks = fetchedTasks
            loaded = true
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }
}
