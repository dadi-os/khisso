import Foundation

/// The clock words the agent sheet and a thread's runs use (relative ages are ``RelativeAge``'s).
enum AgentTime {
    /// A time of day: "4:18 AM".
    static func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute())
    }

    /// The clock time of `date`, with the day when it is not today: "Tue, Nov 17, 4:00 PM".
    static func clockWithDay(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        calendar.isDate(date, inSameDayAs: now) ? clock(date) : "\(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())), \(clock(date))"
    }
}
