import Foundation

/// The entries of one clock minute.
struct MinuteGroup: Identifiable, Equatable {
    let clock: String
    var entries: [RunEntry]

    var id: String { clock + String(entries.first?.ord ?? 0) }
}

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

    /// The entries in groups that share a minute, each group with the one clock time it is drawn under.
    static func inMinutes(_ entries: [RunEntry]) -> [MinuteGroup] {
        var groups: [MinuteGroup] = []
        for entry in entries {
            let clock = AgentTime.clock(entry.at)
            if let last = groups.last, last.clock == clock {
                groups[groups.count - 1].entries.append(entry)
            } else {
                groups.append(MinuteGroup(clock: clock, entries: [entry]))
            }
        }
        return groups
    }

    /// A run as one line of a thread: how long it worked ("Working for 40s" while it runs, "Failed after 3m" when it failed,
    /// else "Worked for 3m") and how many tools it called, left out when none: "Worked for 3m · 6 tool calls".
    static func worked(_ run: RunSummary, now: Date) -> String {
        let span = duration(run, now: now)
        let words = run.endedAt == nil ? "Working for \(span)" : run.outcome == .failed ? "Failed after \(span)" : "Worked for \(span)"
        let calls = run.counts.toolCalls
        return calls == 0 ? words : "\(words) · \(calls) tool \(calls == 1 ? "call" : "calls")"
    }

    /// How long a run took, or has taken as of `now` when it still runs.
    static func duration(_ run: RunSummary, now: Date) -> String {
        RelativeAge.span((run.endedAt ?? now).timeIntervalSince(run.startedAt))
    }

    /// Input keys that name what a tool call acts on, most telling first.
    private static let targetKeys = ["url", "path", "file_path", "id", "to", "to_agent_id", "query", "command", "name", "instruction", "message", "content"]

    /// The longest a call's target is drawn before it is cut, in characters.
    private static let targetMax = 72

    /// What a tool call acts on, read from its input: the first of the well-known keys with text, else the first text value by key, else empty.
    static func target(_ input: JSONValue) -> String {
        guard let fields = input.object else { return "" }
        let text = targetKeys.lazy.compactMap { fields[$0]?.string }.first { !$0.isEmpty }
            ?? fields.keys.sorted().lazy.compactMap { fields[$0]?.string }.first { !$0.isEmpty }
        guard let text else { return "" }
        let oneLine = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return oneLine.count > targetMax ? String(oneLine.prefix(targetMax - 1)) + "…" : oneLine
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
