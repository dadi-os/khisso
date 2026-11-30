import Foundation

/// What the month pager decides without drawing.
enum MonthPaging {
    /// How many months either side of the current one the pager reaches.
    static let reach = 24

    /// The first day of every month the pager reaches, around the month holding `now`.
    static func months(around now: Date, calendar: Calendar = .current) -> [Date] {
        let current = first(of: now, calendar: calendar)
        return (-reach...reach).compactMap { calendar.date(byAdding: .month, value: $0, to: current) }
    }

    /// Local midnight of the first day of the month holding `date`.
    static func first(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .month, for: date)!.start
    }

    /// True when `day` belongs to `month`: its page draws it at full strength; the head and tail days of the
    /// neighbouring months are dimmed.
    static func isFocused(_ day: Date, in month: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(day, equalTo: month, toGranularity: .month)
    }

    /// What one read covers: the whole-week grids of `month` and both neighbours, so a swipe shows plans at once.
    static func window(of month: Date, calendar: Calendar = .current) -> (from: Date, to: Date)? {
        guard let before = calendar.date(byAdding: .month, value: -1, to: month), let after = calendar.date(byAdding: .month, value: 1, to: month),
              let from = PlannerLayout.monthGrid(before, calendar: calendar).first, let last = PlannerLayout.monthGrid(after, calendar: calendar).last,
              let to = calendar.date(byAdding: .day, value: 1, to: last) else { return nil }
        return (from, to)
    }

    /// The day the agenda shows after the pager lands on `month`: `selected` while it lies in the month, else today
    /// when today does, else the month's first day.
    static func selection(keeping selected: Date, in month: Date, now: Date, calendar: Calendar = .current) -> Date {
        if isFocused(selected, in: month, calendar: calendar) { return selected }
        return calendar.startOfDay(for: isFocused(now, in: month, calendar: calendar) ? now : month)
    }
}

/// What a day of the month grid carries under its number: its plans (ahead or today, past, or past and all attended)
/// and whether a task closing that day is past due.
struct MonthMark: Equatable {
    /// Where a day's plans sit in time.
    enum Plans: Equatable { case none, ahead, past, attended }

    let plans: Plans
    let lateTask: Bool

    /// The mark for `day`: its plans' state, its badge, and whether a task closing that day is past due.
    static func of(_ day: Date, plans: [Plan], badge: MonthBadge?, now: Date, calendar: Calendar = .current) -> MonthMark {
        let kept = PlanFilter.on(plans, day: day, calendar: calendar).filter { !$0.declined }
        let late = badge?.pastDue ?? false
        guard !kept.isEmpty else { return MonthMark(plans: .none, lateTask: late) }
        guard calendar.startOfDay(for: day) < calendar.startOfDay(for: now) else { return MonthMark(plans: .ahead, lateTask: late) }
        return MonthMark(plans: kept.allSatisfy { $0.attended == true } ? .attended : .past, lateTask: late)
    }
}
