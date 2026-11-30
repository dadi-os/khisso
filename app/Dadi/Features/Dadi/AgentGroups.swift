import Foundation

/// How the Agents page sorts its agents: the filter the menu narrows them with, the split into Now and the list, and how a
/// conversation's time reads.
enum AgentGroups {
    /// What the page keeps of the agents: Now (working, waiting, unread or standing) and the rest of the active agents.
    struct Split: Equatable {
        let now: [AgentEntry]
        let rest: [AgentEntry]
    }

    /// How the filter menu narrows the page: by unread replies or by what the agent is doing.
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case working = "Working"
        case waiting = "Waiting"
        case unread = "Unread"
        case idle = "Idle"
        case stopped = "Stopped"

        var id: String { rawValue }

        /// The menu's symbol for the choice.
        var symbol: String {
            switch self {
            case .all: "square.grid.2x2"
            case .working: "ellipsis.bubble"
            case .waiting: "circle.dotted"
            case .unread: "envelope.badge"
            case .idle: "moon.zzz"
            case .stopped: "stop.circle"
            }
        }

        /// Whether the filter keeps `entry`.
        func keeps(_ entry: AgentEntry) -> Bool {
            switch self {
            case .all: true
            case .unread: entry.unread > 0
            case .working: entry.presence.state == .working
            case .waiting: entry.presence.state == .waiting
            case .idle: entry.presence.state == .idle
            case .stopped: entry.presence.state == .stopped
            }
        }

        /// How many of `entries` the filter keeps, whatever the search says.
        func count(in entries: [AgentEntry]) -> Int { entries.filter(keeps).count }
    }

    /// `entries` the filter and the search (a name holding `query`) keep, split into Now, ordered by rank then name, and the rest,
    /// the agents with a thread newest first, then those with none by name.
    static func split(_ entries: [AgentEntry], filter: Filter, matching query: String) -> Split {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        let kept = entries.filter { filter.keeps($0) && (needle.isEmpty || $0.name.lowercased().contains(needle)) }
        let now = kept.filter(\.isNow).sorted { ($0.rank, $0.name) < ($1.rank, $1.name) }
        let rest = kept.filter { !$0.isNow }.sorted { a, b in
            switch (a.thread, b.thread) {
            case let (x?, y?): x.lastAt != y.lastAt ? x.lastAt > y.lastAt : a.name < b.name
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): a.name < b.name
            }
        }
        return Split(now: now, rest: rest)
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
