import Foundation

/// How the Agents page sorts its agents: the split into the pinned agents and the list (narrowed only by search), and how
/// a conversation's time reads.
enum AgentGroups {
    /// What the page keeps of the agents: those pinned (replies the owner has not read, and nothing else) and everyone else in
    /// one list, working, waiting and idle together.
    struct Split: Equatable {
        let pinned: [AgentEntry]
        let list: [AgentEntry]
    }

    /// `entries` the search (a name holding `query`) keeps, split into the pinned and the list. Both are ordered one way:
    /// the agents with a thread newest message first (by name on a tie), then those with none by name. What an agent is
    /// doing is no part of the order, so nothing moves when it starts, waits or stops.
    static func split(_ entries: [AgentEntry], matching query: String) -> Split {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        let kept = entries.filter { (needle.isEmpty || $0.name.lowercased().contains(needle)) }.sorted { a, b in
            switch (a.thread, b.thread) {
            case let (x?, y?): x.lastAt != y.lastAt ? x.lastAt > y.lastAt : a.name < b.name
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): a.name < b.name
            }
        }
        return Split(pinned: kept.filter(\.isPinned), list: kept.filter { !$0.isPinned })
    }

    /// The heading of the day `date` falls on: "Today", "Yesterday", else the day itself ("Mon, Oct 26").
    static func dayLabel(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        return date.formatted(Date.FormatStyle(timeZone: calendar.timeZone).weekday(.abbreviated).month(.abbreviated).day())
    }

    /// A conversation's last activity for the right edge of its row: the time today, "Yesterday", else the day.
    static func when(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let label = dayLabel(date, now: now, calendar: calendar)
        guard label == "Today" else {
            return label
        }
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone))
    }
}
