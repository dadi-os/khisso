import Foundation

extension RunEntry {
    /// When the entry happened.
    var at: Date {
        switch self {
        case .message(let entry): entry.at
        case .turn(let turn): turn.at
        }
    }
}

/// The words a thread's run rows and their entries use, and what they derive from a run.
enum RunFormat {
    /// How long a turn thought, from when its step began (the entry before it) to when it was written: "Thought for 12s",
    /// "Thought for 2m 5s", or "Thought" when the start is unknown or under a second; `spoken` says it in words.
    static func thoughtFor(_ startedAt: Date?, _ endedAt: Date, spoken: Bool = false) -> String {
        guard let startedAt else { return "Thought" }
        let seconds = Int(endedAt.timeIntervalSince(startedAt).rounded())
        guard seconds >= 1 else { return "Thought" }
        if spoken {
            return seconds < 60 ? "Thought for \(seconds) seconds" : "Thought for \(seconds / 60) minutes \(seconds % 60) seconds"
        }
        return seconds < 60 ? "Thought for \(seconds)s" : "Thought for \(seconds / 60)m \(seconds % 60)s"
    }

    /// What a run's row leads with: "Working for 40s" while it runs, "Failed after 3m" when it failed, else "Worked for 3m".
    static func worked(_ run: RunSummary, now: Date) -> String {
        let span = duration(run, now: now)
        if run.endedAt == nil { return "Working for \(span)" }
        return run.outcome == .failed ? "Failed after \(span)" : "Worked for \(span)"
    }

    /// A run's button: the lead, how many tools it called (left out when none) and its tokens, "Worked for 3m · 6 tool calls ·
    /// 24k tokens".
    static func label(_ run: RunSummary, now: Date, entries: [RunEntry]? = nil) -> String {
        let calls = toolCalls(run, entries: entries)
        let parts = [worked(run, now: now), calls == 0 ? nil : "\(calls) tool \(calls == 1 ? "call" : "calls")", run.usage.total == 0 ? nil : "\(tokens(run.usage.total)) tokens"]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    /// The button as VoiceOver reads it: "Worked for 3 minutes, 6 tool calls, 24 thousand tokens".
    static func spoken(_ run: RunSummary, now: Date, entries: [RunEntry]? = nil) -> String {
        let calls = toolCalls(run, entries: entries)
        let parts = [RelativeAge.spoken(worked(run, now: now)), calls == 0 ? nil : "\(calls) tool \(calls == 1 ? "call" : "calls")",
                     run.usage.total == 0 ? nil : "\(tokens(run.usage.total, spoken: true)) tokens"]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }

    /// The tool calls a run made, leaving out `yield` (the end of a turn, not work): counted from its entries once they are
    /// read, else Hath's count, which includes it.
    static func toolCalls(_ run: RunSummary, entries: [RunEntry]?) -> Int {
        guard let entries else { return run.counts.toolCalls }
        return entries.reduce(0) { total, entry in
            guard case .turn(let turn) = entry else { return total }
            return total + turn.calls.filter { !isEndOfTurn($0) }.count
        }
    }

    /// Whether a call is the turn's `yield`, the marker that it ended, which the run never shows as a tool call.
    static func isEndOfTurn(_ call: RunToolCall) -> Bool { call.name == "yield" }

    /// A token count in a few figures: "820", "2.4k", "24k", "1.2M"; `spoken` says it in words ("24 thousand").
    static func tokens(_ n: Int, spoken: Bool = false) -> String {
        func figure(_ value: Double) -> String {
            value < 9.95 ? String(format: "%.1f", value).replacingOccurrences(of: ".0", with: "") : String(Int(value.rounded()))
        }
        if Double(n) >= 999_500 { return figure(Double(n) / 1_000_000) + (spoken ? " million" : "M") }
        if n >= 1000 { return figure(Double(n) / 1000) + (spoken ? " thousand" : "k") }
        return String(n)
    }

    /// How long a run took, or has taken as of `now` when it still runs.
    static func duration(_ run: RunSummary, now: Date) -> String {
        RelativeAge.span((run.endedAt ?? now).timeIntervalSince(run.startedAt))
    }

    /// Input keys that name what a tool call acts on, most telling first.
    private static let targetKeys = ["url", "path", "file_path", "id", "to", "to_agent_id", "query", "command", "name", "instruction", "message", "content"]

    /// What a tool call acts on, read from its input: the first of the well-known keys with text, else the first text value by key, else empty.
    static func target(_ input: JSONValue) -> String {
        guard let fields = input.object else { return "" }
        let text = targetKeys.lazy.compactMap { fields[$0]?.string }.first { !$0.isEmpty }
            ?? fields.keys.sorted().lazy.compactMap { fields[$0]?.string }.first { !$0.isEmpty }
        guard let text else { return "" }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// A tool input as label and value rows: an object's keys in order with each value as text (a string as it is, anything
    /// else as compact JSON); any other input as one Input row.
    static func fields(_ input: JSONValue) -> [(label: String, value: String)] {
        guard let object = input.object else {
            return input == .null ? [] : [("Input", pretty(input))]
        }
        return object.keys.sorted().map { key in
            let value = object[key] ?? .null
            return (key.replacingOccurrences(of: "_", with: " "), value.string ?? pretty(value))
        }
    }

    /// A tool input as display text: objects and arrays indented with sorted keys, a string as it is.
    static func pretty(_ value: JSONValue) -> String {
        switch value {
        case .string(let text): return pretty(text: text)
        case .null: return "null"
        case .bool(let flag): return String(flag)
        case .number(let number): return number.rounded() == number ? String(Int(number)) : String(number)
        case .array, .object: return indented(value.foundation) ?? ""
        }
    }

    /// Tool result text as display text: JSON text indented, any other text as it is. A result cut at the server cap may be unfinished JSON; it is shown as received.
    static func pretty(text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{") || trimmed.hasPrefix("["),
              let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)),
              let formatted = indented(object) else { return text }
        return formatted
    }

    /// The text of a raw `tool_result` log row: its `content` when it has text, else the whole payload as JSON.
    static func rawContent(_ log: LogRecord) -> String {
        if let content = log.payload["content"]?.string { return content }
        return indented(JSONValue.object(log.payload).foundation) ?? ""
    }

    private static func indented(_ object: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}

private extension JSONValue {
    /// The value as a Foundation object for JSONSerialization.
    var foundation: Any {
        switch self {
        case .null: NSNull()
        case .bool(let value): value
        case .number(let value): value
        case .string(let value): value
        case .array(let values): values.map(\.foundation)
        case .object(let fields): fields.mapValues(\.foundation)
        }
    }
}
