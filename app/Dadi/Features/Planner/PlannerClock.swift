import Foundation
import Observation

/// PlannerClock is the Planner's one clock: `now`, moved at every minute boundary and when the app comes forward, and `today`,
/// which changes only at midnight. Every live thing on the Planner reads it (the needle, the block that is on, "closes in 17
/// min", a popover's "Starts in 25 min"), so nothing reads `.now` or runs a timer of its own, and a page following today rolls
/// into the new day.
@MainActor
@Observable
final class PlannerClock {
    /// The time as of the last tick.
    private(set) var now: Date
    /// Local midnight of the day `now` is in.
    private(set) var today: Date

    @ObservationIgnored private let read: () -> Date
    @ObservationIgnored private let calendarNow: () -> Calendar

    /// The calendar days are counted in.
    var calendar: Calendar { calendarNow() }

    /// - Parameters:
    ///   - read: the time source; a test passes its own.
    ///   - calendar: the calendar days are counted in, read on each use so a zone change is followed.
    init(read: @escaping () -> Date = { .now }, calendar: @escaping () -> Calendar = { .current }) {
        self.read = read
        calendarNow = calendar
        let at = read()
        now = at
        today = calendar().startOfDay(for: at)
    }

    /// Reads the time again; `today` moves only when the day has changed.
    func tick() {
        let at = read()
        now = at
        let day = calendar.startOfDay(for: at)
        if day != today { today = day }
    }

    /// The next minute boundary after `date`.
    nonisolated static func nextTick(after date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60 + 60)
    }

    /// Ticks on every minute boundary until cancelled.
    func run() async {
        while !Task.isCancelled {
            let wait = max(0.05, Self.nextTick(after: read()).timeIntervalSince(read()))
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            tick()
        }
    }
}
