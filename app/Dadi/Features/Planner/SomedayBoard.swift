import Foundation

/// What Someday decides without drawing, from thaali's `somedayBoard.ts`: the days a task's Schedule menu offers, a day's words and the search.
enum SomedayBoard {
    /// How many days the menu offers, today first.
    static let stripDays = 7

    /// The local days the menu offers: `count` days from today.
    static func days(from now: Date, count: Int = stripDays, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// A day's two words: "Today", "Tomorrow" or a weekday, over the month and day.
    static func tile(_ day: Date, now: Date, calendar: Calendar = .current) -> (name: String, date: String) {
        let steps = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day ?? 0
        let locale = calendar.locale ?? .current
        let name = steps == 0 ? "Today" : steps == 1 ? "Tomorrow" : day.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated))
        return (name, day.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()))
    }

    /// Whether a title or its keeper contains every word of `query`, ignoring case; an empty query matches everything.
    static func matches(title: String, keeper: String?, query: String) -> Bool {
        let hay = "\(title) \(keeper ?? "")".lowercased()
        return query.lowercased().split(whereSeparator: \.isWhitespace).allSatisfy { hay.contains($0) }
    }
}
