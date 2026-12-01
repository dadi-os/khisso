import SwiftUI

/// RelativeAge is the one way Khisso words how long ago or how soon a moment is, and how long something took: compact, with
/// no space between the number and its unit ("now", "45s", "12m", "1h 5m", "5h", "59d" is "8w", "3mo", "2y"), "ago" after
/// a past moment and "in" before a future one. VoiceOver hears the long form: `spoken` turns every compact age in a string
/// back into words, and `spokenAges` sets that as a view's label.
enum RelativeAge {
    /// `date` against `now`: "now" inside five seconds, else "12m ago" or "in 12m".
    static func text(_ date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if abs(seconds) < 5 { return "now" }
        return seconds < 0 ? "\(span(seconds)) ago" : "in \(span(seconds))"
    }

    /// How long `seconds` is, at the coarsest unit that still says something: "45s", "12m", "1h 5m" (minutes kept under
    /// three hours), "5h", "9d", "8w" (from two weeks), "3mo" (from sixty days), "2y".
    static func span(_ seconds: TimeInterval) -> String {
        let total = Int(abs(seconds).rounded())
        if total < 60 { return "\(total)s" }
        let minutes = total / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 {
            let rest = minutes % 60
            return hours < 3 && rest > 0 ? "\(hours)h \(rest)m" : "\(hours)h"
        }
        let days = hours / 24
        if days < 14 { return "\(days)d" }
        if days < 60 { return "\(days / 7)w" }
        if days < 365 { return "\(days / 30)mo" }
        return "\(days / 365)y"
    }

    /// `text` with every compact age read out in words, for VoiceOver: "Last active 5h ago" is "Last active 5 hours ago".
    static func spoken(_ text: String) -> String {
        text.replacing(#/\b(\d+)(mo|s|m|h|d|w|y)\b/#) { match in
            let n = Int(match.output.1) ?? 0
            let unit = switch match.output.2 {
            case "s": "second"
            case "m": "minute"
            case "h": "hour"
            case "d": "day"
            case "w": "week"
            case "mo": "month"
            default: "year"
            }
            return "\(n) \(unit)\(n == 1 ? "" : "s")"
        }
    }
}

extension View {
    /// Labels the view for VoiceOver with `text`, its compact ages read out in words.
    func spokenAges(_ text: String) -> some View {
        accessibilityLabel(RelativeAge.spoken(text))
    }
}
