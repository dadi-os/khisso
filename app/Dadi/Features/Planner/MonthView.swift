import SwiftUI

/// The month: a grid of day numbers (its name is the top bar's label) that pages sideways a month at a time, each day with a small mark
/// for its plans (ahead, past, attended) and a late dot for a past-due task, today ringed and the chosen day filled,
/// the neighbouring months' head and tail days faint. Under the grid the chosen day's agenda reads as the Day view's
/// rows, plans open their sheet and tasks tick; only the agenda scrolls. "Open day" shows the day in Day.
struct MonthView: View {
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions
    let online: Bool
    /// Shows `day` in the Day view.
    let openDay: (Date) -> Void
    /// True in landscape, where the grid stands beside the chosen day's agenda instead of over it.
    var split = false

    /// The height of one week of the grid in portrait; the pager holds six so the agenda never moves.
    static let weekHeight: CGFloat = 48
    private var rowHeight: CGFloat { split ? 38 : Self.weekHeight }

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var month: Date? = MonthPaging.first(of: .now)
    @State private var selected = Calendar.current.startOfDay(for: .now)
    @State private var plans: [Plan] = []
    @State private var lists: [String: [PlanTask]] = [:]
    @State private var loaded = false
    @State private var error: String?
    @State private var readAt: Date?
    @State private var retries = 0

    private var focus: Date { month ?? MonthPaging.first(of: .now) }

    var body: some View {
        VStack(spacing: Spacing.x2) {
            if loaded { FeedBanner(online: online, error: error, readAt: readAt).padding(.horizontal, Spacing.x5) }
            if !loaded && error == nil {
                MonthSkeleton().padding(.horizontal, Spacing.x5).frame(maxHeight: .infinity, alignment: .top)
            } else if !loaded, let error {
                ErrorCard(service: "Yaad", status: nil, message: error) { retries += 1 }.padding(.horizontal, Spacing.x5).frame(maxHeight: .infinity, alignment: .top)
            } else {
                Group {
                    if split {
                        SplitPane(leadingShare: 0.46) {
                            ScrollView {
                                VStack(spacing: 0) {
                                    weekdays
                                    pager
                                }
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            }
                            .scrollIndicators(.hidden)
                        } trailing: {
                            agenda
                        }
                    } else {
                        VStack(spacing: Spacing.x3) {
                            VStack(spacing: 0) {
                                weekdays.padding(.top, Spacing.x3)
                                pager
                            }
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
                            .padding(.horizontal, Spacing.x3)
                            agenda
                        }
                    }
                }
                .opacity(online ? 1 : 0.6)
                .refreshable { await load() }
            }
        }
        .preference(key: PlannerLabelKey.self, value: focus.formatted(.dateTime.month(.wide).year()))
        .task(id: PeriodReload(start: focus, change: planner.changes, retry: retries)) { await load() }
        .onChange(of: month) { _, next in
            if let next { selected = MonthPaging.selection(keeping: selected, in: next, now: .now) }
        }
        .sensoryFeedback(.pick, trigger: month)
        .sensoryFeedback(.pick, trigger: selected)
    }

    private func choose(_ day: Date) {
        selected = Calendar.current.startOfDay(for: day)
        if !MonthPaging.isFocused(day, in: focus) { withAnimation(Motion.settle) { month = MonthPaging.first(of: day) } }
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(Array(PlannerLayout.monthGrid(focus).prefix(7)), id: \.self) { day in
                Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.caption2.weight(.semibold)).foregroundStyle(.inkMuted).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.bottom, Spacing.x1)
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(MonthPaging.months(around: .now), id: \.self) { first in
                    grid(of: first).containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $month)
        .clipped()
        .frame(height: 6 * rowHeight)
    }

    private func grid(of first: Date) -> some View {
        let shown = actions.shown(plans)
        let now = Date.now
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(PlannerLayout.monthGrid(first), id: \.self) { day in
                cell(day, month: first, mark: MonthMark.of(day, plans: shown, badge: lists[TaskLogic.key(day)].map { TaskLogic.monthBadge(actions.ticker.shown($0), on: day) }, now: now))
            }
        }
        .padding(.horizontal, Spacing.x5)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func cell(_ day: Date, month: Date, mark: MonthMark) -> some View {
        let calendar = Calendar.current
        let chosen = calendar.isDate(day, inSameDayAs: selected)
        let today = calendar.isDateInToday(day)
        return Button { choose(day) } label: {
            VStack(spacing: Spacing.x1) {
                Text(day.formatted(.dateTime.day()))
                    .font(.body.weight(chosen || today ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(chosen ? Color.bone : today ? .sageDeep : .ink)
                    .frame(width: split ? 28 : 36, height: split ? 28 : 36)
                    .glassEffect(chosen ? .regular.tint(.sageDeep) : .identity, in: .circle)
                    .overlay { if today && !chosen { Circle().strokeBorder(Color.sageDeep.opacity(0.55), lineWidth: 1.5) } }
                HStack(spacing: 2) {
                    if let tone = Self.tone(mark.plans) { Circle().fill(tone).frame(width: 5, height: 5) }
                    if mark.lateTask { Circle().fill(Color.lateDot).frame(width: 5, height: 5) }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: rowHeight)
            .opacity(MonthPaging.isFocused(day, in: month) ? 1 : 0.38)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel((today ? "Today, " : "") + day.formatted(.dateTime.weekday(.wide).month().day()) + Self.words(mark))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private static func tone(_ plans: MonthMark.Plans) -> Color? {
        switch plans {
        case .none: nil
        case .ahead: .sage
        case .past: .inkFaint
        case .attended: .sageDeep
        }
    }

    private static func words(_ mark: MonthMark) -> String {
        let plans = switch mark.plans {
        case .none: ""
        case .ahead: ", has plans"
        case .past: ", had plans"
        case .attended: ", attended"
        }
        return plans + (mark.lateTask ? ", a task is past due" : "")
    }

    /// The chosen day: its name with "Open day" at the right, then its plans and the tasks closing that day.
    private var agenda: some View {
        let own = PlanFilter.agenda(actions.shown(plans), day: selected)
        let closing = (lists[TaskLogic.key(selected)] ?? []).filter { $0.closesAt.map { Calendar.current.isDate($0, inSameDayAs: selected) } == true }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(selected.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.headline).foregroundStyle(.ink)
                Spacer()
                Button { openDay(selected) } label: {
                    Label("Open day", systemImage: "arrow.up.forward").font(.subheadline.weight(.semibold))
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
                .buttonStyle(.glass)
            }
            .padding(.horizontal, Spacing.x5)
            ScrollView {
                if !own.isEmpty || !closing.isEmpty {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        rows(own, tasks: closing, now: context.date)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.bottom, split ? Spacing.x6 : 140, for: .scrollContent)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func rows(_ own: [Plan], tasks: [PlanTask], now: Date) -> some View {
        let today = Calendar.current.isDate(selected, inSameDayAs: now)
        let nextID = today ? PlanTime.nextPlanID(PlanFilter.grid(own), now: now) : nil
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: WidgetLogic.gap) {
                ForEach(own) { plan in
                    Button { actions.sheet = .plan(plan) } label: {
                        PlanRow(plan: plan, current: PlanFilter.isCurrent(plan, now: now), state: PlanTime.state(plan, now: now, nextID: nextID), now: now, timeColumn: 68, actions: actions)
                    }
                    .buttonStyle(.plain)
                }
            }
            if !tasks.isEmpty {
                Text("Tasks").font(.caption.weight(.semibold)).foregroundStyle(.inkFaint).padding(.top, Spacing.x4).padding(.bottom, Spacing.x1)
                ForEach(tasks) { task in
                    ChecklistRow(task: task, done: actions.ticker.isDone(task), now: now) {
                        actions.ticker.tick(id: task.id, title: task.title, done: !actions.ticker.isDone(task))
                    } open: { actions.sheet = .task(task) }
                }
            }
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.top, Spacing.x1)
    }

    private func load() async {
        let days = PlannerLayout.monthGrid(focus)
        guard let window = MonthPaging.window(of: focus) else { return }
        do {
            async let monthly = planner.plans(from: window.from, to: window.to)
            async let tasks = planner.taskLists(for: days)
            let (fetched, t) = try await (monthly, tasks)
            actions.settle(fetched)
            actions.ticker.settle()
            withAnimation(Motion.settle) {
                plans = fetched
                lists.merge(t) { _, new in new }
            }
            error = nil
            readAt = .now
            loaded = true
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }
}
