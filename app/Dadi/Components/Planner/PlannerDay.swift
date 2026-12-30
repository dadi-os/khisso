import Foundation

/// DateMark is what a day carries on the week rail and in Go to date: whether it holds a plan the owner keeps, how many open tasks
/// close on it, and whether one of those is past due.
struct DateMark: Equatable {
    /// The day holds a plan that is not declined.
    var plans = false
    /// Open tasks closing that day.
    var due = 0
    /// One of them is past due.
    var late = false

    /// Words for VoiceOver after the day's name: ", has plans, 2 due".
    var spoken: String {
        (plans ? ", has plans" : "") + (due > 0 ? ", \(due) \(late ? "past due" : "due")" : "")
    }

    /// The mark of each of `days` (local midnights): kept plans from `plans`, and the open tasks of `horizon` by the day they close.
    static func marks(days: [Date], plans: [Plan], horizon: [PlanTask], now: Date, calendar: Calendar = .current) -> [Date: DateMark] {
        let kept = plans.filter { !$0.declined }
        var closing: [Date: (count: Int, late: Bool)] = [:]
        for task in horizon where !task.done {
            guard let close = task.closesAt else { continue }
            let day = calendar.startOfDay(for: close)
            let entry = closing[day] ?? (0, false)
            closing[day] = (entry.count + 1, entry.late || task.pastDue || close < now)
        }
        var marks: [Date: DateMark] = [:]
        for day in days.map({ calendar.startOfDay(for: $0) }) {
            let mark = DateMark(plans: kept.contains { PlanFilter.overlaps($0, day: day, calendar: calendar) }, due: closing[day]?.count ?? 0, late: closing[day]?.late ?? false)
            if mark != DateMark() { marks[day] = mark }
        }
        return marks
    }
}

/// PlannerDay is one day of the Planner, derived once from the plans and tasks Yaad returned and the clock: what is pinned
/// above the hours, the blocks on the axis, what is on and next, the task groups, how many are left, the free time, and the
/// day in a line. The page, the Due popover, Go to date and the watch's snapshot all read this and compute nothing themselves.
struct PlannerDay {
    /// The least gap between two plans that counts as free time.
    static let freeMinimum: TimeInterval = 30 * 60
    /// How many pinned plans show as chips before the rest fold behind `+N`.
    static let chips = 2

    /// Local midnight of the day.
    let day: Date
    /// The day holds the clock's `now`.
    let isToday: Bool
    /// When this was derived.
    let now: Date
    /// All-day plans and plans covering the whole day, earliest first.
    let pinned: [Plan]
    /// The timed plans as blocks on the axis, with lanes for overlaps.
    let segments: [PlannerLayout.Segment]
    /// What is on and next; nil on any day but today.
    let standing: DayStanding<Plan>?
    /// The day's tasks as the Checklist groups them; a ticked row stays in its group until it has left.
    let groups: TaskGroups
    /// Tasks ticked, with the owner's unsaved ticks counted.
    let done: Int
    /// Every task the day lists.
    let total: Int
    /// False until the day's tasks have been read.
    let tasksRead: Bool
    /// Free seconds between the day's kept timed plans.
    let free: TimeInterval

    /// - Parameters:
    ///   - plans: every plan held; the ones on `day` are picked out.
    ///   - tasks: the day's tasks with unsaved ticks over them; nil until they have been read.
    ///   - placed: the same tasks as their rows are placed (a ticked row waits before it changes group); `tasks` when nil.
    init(day: Date, plans: [Plan], tasks: [PlanTask]?, placed: [PlanTask]? = nil, now: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: day)
        self.day = start
        self.now = now
        isToday = calendar.isDate(now, inSameDayAs: start)
        pinned = PlanFilter.pinned(plans, on: start, calendar: calendar)
        let timed = PlanFilter.timed(plans, on: start, calendar: calendar)
        segments = PlannerLayout.segments(timed, on: start, calendar: calendar)
        standing = isToday ? DayStanding(timed, now: now) : nil
        groups = TaskLogic.groups(placed ?? tasks ?? [], on: start, calendar: calendar)
        (done, total) = TaskLogic.progress(TaskLogic.groups(tasks ?? [], on: start, calendar: calendar))
        tasksRead = tasks != nil
        free = PlanTime.freeBetween(timed, minimum: Self.freeMinimum)
    }

    /// Tasks still to check: past due and open.
    var left: Int { total - done }

    /// Something in the day's list is past due.
    var hasPastDue: Bool { !groups.pastDue.isEmpty }

    /// The pinned plans that show as chips.
    var chips: [Plan] { Array(pinned.prefix(Self.chips)) }

    /// The pinned plans behind `+N`.
    var folded: [Plan] { Array(pinned.dropFirst(Self.chips)) }

    /// The plans the owner keeps that the day draws.
    var keptPlans: Int { (pinned + segments.map(\.block)).filter { !$0.declined }.count }

    /// Nothing is drawn on the day.
    var isEmpty: Bool { pinned.isEmpty && segments.isEmpty }

    /// Where `plan` stands against the clock; a plan on another day is past or later by its dates.
    func state(of plan: Plan) -> TimeState {
        PlanTime.state(plan, now: now, nextID: standing?.next?.id)
    }

    /// The day in a line: "3 plans · 2 h free · 2 due"; nil when the day has none of them.
    var summary: String? {
        var parts: [String] = []
        if keptPlans > 0 { parts.append(keptPlans == 1 ? "1 plan" : "\(keptPlans) plans") }
        if free > 0 { parts.append("\(Phrase.duration(free)) free") }
        if left > 0 { parts.append("\(left) due") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// What the needle says to VoiceOver: the time, what is on and until when, and what is next.
    func needleWords(calendar: Calendar = .current) -> String {
        var words = ["Now, \(Phrase.clock(now, calendar: calendar))"]
        if let current = standing?.current, let end = current.endAt { words.append("\(current.title) until \(Phrase.clock(end, calendar: calendar))") }
        if let next = standing?.next { words.append("Next, \(next.title) at \(Phrase.clock(next.startAt, calendar: calendar))") }
        return words.joined(separator: ". ")
    }
}
