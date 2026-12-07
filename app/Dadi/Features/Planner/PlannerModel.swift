import Foundation
import Observation

/// PlannerModel is what the Planner page holds: the day it shows, the one window of plans every part reads (the timeline, the
/// neighbouring days of a swipe, the rail's marks, Go to date), the shown day's tasks, the horizon tasks the marks are made
/// from, and how the last reads went. `snapshot(of:)` is the one place a day is derived.
@MainActor
@Observable
final class PlannerModel {
    /// The Planner's clock.
    let clock: PlannerClock
    /// The writes, whose unsaved answers and ticks are laid over what Yaad returned.
    let actions: PlannerActions
    @ObservationIgnored private let store: PlannerStore

    /// The chosen day; nil while the page follows today, so it rolls over at midnight.
    private(set) var selection: Date?
    /// Every plan touching `covered`.
    private(set) var plans: [Plan] = []
    /// The days the held plans cover.
    private(set) var covered: DateInterval?
    /// The tasks read for a day, by its `yyyy-MM-dd` key.
    private(set) var dayTasks: [String: [PlanTask]] = [:]
    /// The open tasks up to the window's last day, which the marks bucket by close day.
    private(set) var horizon: [PlanTask] = []
    /// True once plans have been read.
    private(set) var loaded = false
    /// Why the last read of plans failed.
    private(set) var plansError: String?
    /// Why the last read of the shown day's tasks failed.
    private(set) var tasksError: String?
    /// When the shown plans last arrived.
    private(set) var readAt: Date?
    /// The month Go to date browses, kept inside the window.
    @ObservationIgnored private var browsed: DateInterval?

    init(store: PlannerStore, actions: PlannerActions) {
        self.store = store
        self.actions = actions
        clock = actions.clock
    }

    /// The day the page shows.
    var day: Date { selection ?? clock.today }

    /// Shows `date`; choosing today goes back to following the clock.
    func show(_ date: Date) {
        let start = clock.calendar.startOfDay(for: date)
        let next: Date? = start == clock.today ? nil : start
        if next != selection { selection = next }
    }

    /// Goes back to today.
    func showToday() {
        if selection != nil { selection = nil }
    }

    /// `date` as the page, the popovers and the watch read it, with unsaved answers and ticks over Yaad's.
    func snapshot(of date: Date) -> PlannerDay {
        let tasks = dayTasks[TaskLogic.key(date, calendar: clock.calendar)]
        return PlannerDay(day: date, plans: actions.shown(plans), tasks: tasks.map(actions.ticker.shown), placed: tasks.map(actions.ticker.placed), now: clock.now, calendar: clock.calendar)
    }

    /// The shown day.
    var shown: PlannerDay { snapshot(of: day) }

    /// The marks of `days`.
    func marks(for days: [Date]) -> [Date: DateMark] {
        DateMark.marks(days: days, plans: actions.shown(plans), horizon: actions.ticker.shown(horizon), now: clock.now, calendar: clock.calendar)
    }

    /// The window one read covers for `date`: its month's whole weeks and a week each side.
    static func window(for date: Date, calendar: Calendar) -> DateInterval {
        let grid = PlannerLayout.monthGrid(date, calendar: calendar)
        let first = grid.first ?? calendar.startOfDay(for: date)
        let last = grid.last ?? first
        return DateInterval(start: calendar.date(byAdding: .day, value: -7, to: first) ?? first, end: calendar.date(byAdding: .day, value: 8, to: last) ?? last)
    }

    /// True when the held plans cover `date` and both its neighbours, so a swipe either way is already drawn.
    func covers(_ date: Date) -> Bool {
        let start = clock.calendar.startOfDay(for: date)
        guard let covered, let before = clock.calendar.date(byAdding: .day, value: -1, to: start), let after = clock.calendar.date(byAdding: .day, value: 2, to: start) else { return false }
        return covered.start <= before && after <= covered.end
    }

    /// Reads everything again: the window's plans, the shown day's tasks and the horizon tasks. What is held stays when a read fails.
    func reload() async {
        let target = day
        let calendar = clock.calendar
        let base = Self.window(for: target, calendar: calendar)
        let span = browsed.map { DateInterval(start: min(base.start, $0.start), end: max(base.end, $0.end)) } ?? base
        let key = TaskLogic.key(target, calendar: calendar)
        let lastDay = calendar.date(byAdding: .day, value: -1, to: span.end) ?? span.end
        async let plansRead = readPlans(from: span.start, to: span.end)
        async let tasksRead = readTasks(on: key)
        async let horizonRead = readTasks(on: TaskLogic.key(lastDay, calendar: calendar))
        let (p, t, h) = await (plansRead, tasksRead, horizonRead)
        if Task.isCancelled { return }
        switch p {
        case .success(let read):
            actions.settle(read)
            (plans, covered, loaded, plansError, readAt) = (read, span, true, nil, clock.now)
        case .failure(let error):
            plansError = error.localizedDescription
        }
        apply(t, key: key)
        if case .success(let read) = h { horizon = read }
    }

    /// Reads the shown day's tasks, and everything when the day has left the window.
    func loadDay() async {
        guard covered != nil else { return }
        guard covers(day) else { return await reload() }
        let key = TaskLogic.key(day, calendar: clock.calendar)
        let read = await readTasks(on: key)
        if Task.isCancelled { return }
        apply(read, key: key)
    }

    /// Widens the window to `month` and the months beside it (the six weeks each draws), for Go to date and the pages a swipe
    /// brings in, and reads it when it is not held.
    func browse(month: Date) async {
        let calendar = clock.calendar
        guard let before = calendar.date(byAdding: .month, value: -1, to: month), let after = calendar.date(byAdding: .month, value: 1, to: month),
              let first = PlannerLayout.monthGrid(before, calendar: calendar).first, let afterFirst = PlannerLayout.monthGrid(after, calendar: calendar).first,
              let end = calendar.date(byAdding: .day, value: 42, to: afterFirst) else { return }
        browsed = DateInterval(start: first, end: end)
        if let covered, covered.start <= first, end <= covered.end { return }
        await reload()
    }

    /// Forgets the month Go to date browsed.
    func endBrowsing() {
        browsed = nil
    }

    private func apply(_ read: Result<[PlanTask], Error>, key: String) {
        switch read {
        case .success(let tasks):
            actions.ticker.settle()
            dayTasks[key] = tasks
            tasksError = nil
        case .failure(let error):
            tasksError = error.localizedDescription
        }
    }

    private func readPlans(from: Date, to: Date) async -> Result<[Plan], Error> {
        do { return .success(try await store.plans(from: from, to: to)) } catch { return .failure(error) }
    }

    private func readTasks(on key: String) async -> Result<[PlanTask], Error> {
        do { return .success(try await store.tasks(on: key)) } catch { return .failure(error) }
    }
}
