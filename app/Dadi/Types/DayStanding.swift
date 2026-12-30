import Foundation

/// ClockSpan is something that takes time on a day: a plan on the phone, a block of the watch's snapshot.
protocol ClockSpan {
    var startAt: Date { get }
    /// When it ends on the clock; nil for something with no end or that runs all day, which is never on or next.
    var clockEnd: Date? { get }
    /// The owner declined it: it is never on or next.
    var declined: Bool { get }
}

/// DayStanding is where a day stands against the clock: what is on and what is next among the day's kept, timed spans. The
/// one place that decides it, for the Planner page (the block's look, the needle's spoken words) and the watch (Now, Up next).
struct DayStanding<Span: ClockSpan> {
    /// The span that is on at `now`: the earliest started one that has not ended.
    let current: Span?
    /// The earliest span that starts after `now`.
    let next: Span?

    /// - Parameter spans: the day's spans, in any order; declined ones and those with no clock end are left out.
    init(_ spans: [Span], now: Date) {
        let kept = spans.filter { !$0.declined && $0.clockEnd != nil }.sorted { $0.startAt < $1.startAt }
        current = kept.first { span in span.startAt <= now && span.clockEnd.map { now < $0 } == true }
        next = kept.first { $0.startAt > now }
    }
}
