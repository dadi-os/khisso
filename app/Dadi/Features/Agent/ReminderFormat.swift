import Foundation

/// A reminder in the few words the agent sheet uses: its name (the title, else the note's first line) and how it repeats
/// ("Daily 9:20 AM, 1:10 PM, 7:40 PM", "Weekdays 8:00 AM", "Every 20 min", "Once"), never a sentence.
enum ReminderFormat {
    private static let order: [Weekday] = [.mon, .tue, .wed, .thu, .fri, .sat, .sun]

    /// What a row and the popover call it: its title, else its note's first line.
    static func name(_ reminder: Reminder) -> String {
        if let title = reminder.title, !title.isEmpty { return title }
        return reminder.note.split(whereSeparator: \.isNewline).first.map(String.init) ?? reminder.note
    }

    /// Whether it repeats.
    static func repeats(_ reminder: Reminder) -> Bool { reminder.recurrence != nil }

    /// How it repeats, in one short phrase: "Daily 9:20 AM, 1:10 PM", "Weekdays 8:00 AM", "Mon, Thu 6:00 PM", "Every 20 min,
    /// 3 times, until Dec 20", or "Once" for a one-shot. The day it ends is the day in `zone`, the phone's own unless given.
    static func cadence(_ reminder: Reminder, now: Date = .now, zone: TimeZone = .current) -> String {
        guard let recurrence = reminder.recurrence else { return "Once" }
        var words: String
        if let minutes = recurrence.everyMinutes {
            words = "Every \(span(minutes))"
        } else {
            let times = (recurrence.atLocal ?? []).compactMap(time).joined(separator: ", ")
            words = [days(recurrence.days), times].filter { !$0.isEmpty }.joined(separator: " ")
        }
        if let runs = recurrence.maxRuns { words += ", \(runs) \(runs == 1 ? "time" : "times")" }
        if let until = recurrence.until { words += ", until \(day(until, now: now, zone: zone))" }
        return words
    }

    /// The day a cadence ends, as that day falls in `zone`: "Dec 20", with the year when it is not this year's there;
    /// `spoken` names the month in full.
    static func day(_ date: Date, now: Date, zone: TimeZone = .current, spoken: Bool = false) -> String {
        var style = spoken ? Date.FormatStyle.dateTime.month(.wide).day() : .dateTime.month(.abbreviated).day()
        style.timeZone = zone
        var calendar = Calendar.current
        calendar.timeZone = zone
        return date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? style : style.year())
    }

    /// The cadence as VoiceOver reads it: "repeats weekdays at 8:00 AM", "repeats daily at 9:20 AM until December 20", or
    /// "once".
    static func spoken(_ reminder: Reminder, now: Date = .now, zone: TimeZone = .current) -> String {
        guard let recurrence = reminder.recurrence else { return "once" }
        let ends = recurrence.until.map { " until \(day($0, now: now, zone: zone, spoken: true))" } ?? ""
        if let minutes = recurrence.everyMinutes { return "repeats every \(span(minutes))\(ends)" }
        let times = (recurrence.atLocal ?? []).compactMap(time).joined(separator: ", ")
        return "repeats \(days(recurrence.days).lowercased()) at \(times)\(ends)"
    }

    /// Days in words: "Daily", "Weekdays", "Weekends", or the named days in week order.
    static func days(_ days: [Weekday]?) -> String {
        guard let days, !days.isEmpty, days.count != order.count else { return "Daily" }
        let kept = order.filter(days.contains)
        if kept == [.mon, .tue, .wed, .thu, .fri] { return "Weekdays" }
        if kept == [.sat, .sun] { return "Weekends" }
        return kept.map { $0.rawValue.capitalized }.joined(separator: ", ")
    }

    /// A local `HH:MM` with its AM or PM mark: "07:30" reads "7:30 AM"; nil when it is not `HH:MM`.
    static func time(_ at: String) -> String? {
        let parts = at.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return "\(parts[0] % 12 == 0 ? 12 : parts[0] % 12):\(String(format: "%02d", parts[1])) \(parts[0] < 12 ? "AM" : "PM")"
    }

    /// An interval in the fewest words: "20 min", "2 h", "1 h 30 min".
    private static func span(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// The reminders the sheet lists: the active ones, soonest first (an ended one has nothing left to do or cancel).
    static func listed(_ reminders: [Reminder]) -> [Reminder] {
        reminders.filter(\.active).sorted { $0.nextRunAt < $1.nextRunAt }
    }
}
