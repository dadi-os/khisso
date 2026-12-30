import Foundation

/// The one place that says where a plan Yaad returns is drawn on a day: pinned above the hours (all day, or covering the whole
/// day), as a block on the axis (timed, with an end; an overnight plan is a block on each day it touches), or not on a day at
/// all (a start with no end waits in Someday).
enum PlanFilter {
    /// A plan's start and end; an all-day plan covers its first day through its last.
    static func span(_ plan: Plan, calendar: Calendar = .current) -> (start: Date, end: Date) {
        let end = plan.endAt ?? plan.startAt
        guard plan.allDay else { return (plan.startAt, end) }
        let lastDay = calendar.startOfDay(for: end)
        return (calendar.startOfDay(for: plan.startAt), calendar.date(byAdding: .day, value: 1, to: lastDay)!.addingTimeInterval(-0.001))
    }

    /// True when any part of `plan` falls on `day`, so a multi-day plan shows on each of its days.
    static func overlaps(_ plan: Plan, day: Date, calendar: Calendar = .current) -> Bool {
        let (start, end) = span(plan, calendar: calendar)
        let from = calendar.startOfDay(for: day)
        let to = calendar.date(byAdding: .day, value: 1, to: from)!
        return start < to && end >= from
    }

    /// True when `plan` is pinned above `day`'s hours: all day, or timed and covering the whole of the day.
    static func isPinned(_ plan: Plan, on day: Date, calendar: Calendar = .current) -> Bool {
        guard !plan.allDay else { return overlaps(plan, day: day, calendar: calendar) }
        let from = calendar.startOfDay(for: day)
        guard let end = plan.endAt, let to = calendar.date(byAdding: .day, value: 1, to: from) else { return false }
        return plan.startAt <= from && end >= to
    }

    /// The plans pinned above `day`'s hours, earliest first.
    static func pinned(_ plans: [Plan], on day: Date, calendar: Calendar = .current) -> [Plan] {
        plans.filter { isPinned($0, on: day, calendar: calendar) }.sorted { ($0.startAt, $0.title) < ($1.startAt, $1.title) }
    }

    /// The plans drawn as blocks on `day`'s axis: timed, with an end, touching the day and not covering all of it.
    static func timed(_ plans: [Plan], on day: Date, calendar: Calendar = .current) -> [Plan] {
        let from = calendar.startOfDay(for: day)
        let to = calendar.date(byAdding: .day, value: 1, to: from)!
        return plans.filter { plan in
            guard !plan.allDay, let end = plan.endAt, plan.startAt < to, end > from else { return false }
            return !isPinned(plan, on: day, calendar: calendar)
        }
        .sorted { $0.startAt < $1.startAt }
    }

    /// The plans with a start and nothing to draw on an axis: no end, and not all day. They wait in Someday.
    static func loose(_ plans: [Plan]) -> [Plan] {
        plans.filter { $0.endAt == nil && !$0.allDay }.sorted { $0.startAt < $1.startAt }
    }

    /// A multi-day plan's span in words ("Nov 21 – 22", "Nov 30 – Dec 2"); nil for a plan inside one day.
    static func spanRange(_ plan: Plan, calendar: Calendar = .current) -> String? {
        let (start, end) = span(plan, calendar: calendar)
        guard let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: start)), end >= next else { return nil }
        let month = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated)
        let sameMonth = calendar.component(.month, from: start) == calendar.component(.month, from: end)
        return "\(start.formatted(month)) \(calendar.component(.day, from: start)) – \(sameMonth ? "" : end.formatted(month) + " ")\(calendar.component(.day, from: end))"
    }
}

/// Calendar arithmetic the Planner's views share.
enum PlannerCalendar {
    /// Monday at local midnight of the week holding `date`.
    static func monday(of date: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: -((calendar.component(.weekday, from: start) + 5) % 7), to: start)!
    }
}

/// Who a plan or task's owner is for messaging.
enum PlanOwner {
    /// Owners that are a source, not an agent: nothing to message.
    static let sources: Set<String> = ["manual", "ingest"]

    /// The agent to message about something owned by `owner`: its id while that agent is running; nil for a
    /// source and for an agent that has retired.
    static func agent(_ owner: String, active: (String) -> Bool) -> String? {
        sources.contains(owner) || !active(owner) ? nil : owner
    }

    /// The agent id that keeps `owner`'s item, or nil when it is a source no agent keeps.
    static func keptBy(_ owner: String) -> String? {
        sources.contains(owner) ? nil : owner
    }
}

extension Plan {
    /// "Attended", "Didn't attend", or nil while the owner has not said.
    var attendedLabel: String? {
        attended.map { $0 ? "Attended" : "Didn’t attend" }
    }
}
