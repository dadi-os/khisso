import SwiftUI

/// The words a thread's work blocks and their entries use.
enum WorkFormat {
    /// What a finished block's pill leads with: "Failed after 3m" when its newest entry is a failure, else "Worked for 3m",
    /// from the time it spent working (Hath's `active_ms`, gaps left out).
    static func worked(_ block: WorkBlock) -> String {
        let span = RelativeAge.span(Double(block.activeMs) / 1000)
        return block.failed ? "Failed after \(span)" : "Worked for \(span)"
    }

    /// The quieter facts after the lead: its tool calls (left out when none) and every token its calls moved: " · 6 tool calls
    /// · 24k tokens".
    static func facts(_ block: WorkBlock) -> String {
        let calls = block.toolCalls, total = block.usage.total
        let parts = [calls == 0 ? nil : "\(calls) tool \(calls == 1 ? "call" : "calls")", total == 0 ? nil : "\(tokens(total)) tokens"]
        return parts.compactMap { $0 }.map { " · \($0)" }.joined()
    }

    /// The pill as VoiceOver reads it: "Worked for 3 minutes, 6 tool calls, 24 thousand tokens".
    static func spoken(_ block: WorkBlock) -> String {
        let calls = block.toolCalls, total = block.usage.total
        let parts = [RelativeAge.spoken(worked(block)), calls == 0 ? nil : "\(calls) tool \(calls == 1 ? "call" : "calls")",
                     total == 0 ? nil : "\(tokens(total, spoken: true)) tokens"]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }

    /// Who an arrival in a block is from, in words: "Reminder", "Helper reported", "Stopped", or "Planner sent a message" (`name` of the
    /// sending agent's id).
    static func arrival(_ message: DurableMessage, name: (String) -> String) -> String {
        switch message.kind {
        case .reminder: "Reminder"
        case .helperResult, .toolResult, .watch, .failure: reportWords(message.kind!)
        case .message, .utterance, nil: message.fromAgentId.map { "\(name($0)) sent a message" } ?? "A message arrived"
        }
    }

    /// What each of Hath's reports is called in the thread; a failure's reason follows it in the wake line.
    static func reportWords(_ kind: MessageKind) -> String {
        switch kind {
        case .helperResult: "Helper reported"
        case .toolResult: "Tool result"
        case .watch: "Wait timed out"
        case .failure: "Stopped"
        case .message, .reminder, .utterance: ""
        }
    }

    /// A failure's reason cut to its first line, at most 120 characters (the whole of it is in the block).
    static func failureReason(_ content: String) -> String {
        let line = (content.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        return line.count > 120 ? String(line.prefix(119)).trimmingCharacters(in: .whitespaces) + "…" : line
    }

    /// The muted red a failure reads in: its words only, never a fill, badge or icon.
    static let failureTint = Color.danger.mix(with: .inkFaint, by: 0.38)

    /// A token count in a few figures: "820", "2.4k", "24k", "1.2M"; `spoken` says it in words ("24 thousand").
    static func tokens(_ n: Int, spoken: Bool = false) -> String {
        func figure(_ value: Double) -> String {
            value < 9.95 ? String(format: "%.1f", value).replacingOccurrences(of: ".0", with: "") : String(Int(value.rounded()))
        }
        if Double(n) >= 999_500 { return figure(Double(n) / 1_000_000) + (spoken ? " million" : "M") }
        if n >= 1000 { return figure(Double(n) / 1000) + (spoken ? " thousand" : "k") }
        return String(n)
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
