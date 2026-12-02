import Foundation

/// A tool call's result inside a run.
struct RunToolResult: Decodable, Sendable, Hashable {
    /// Cut to the server cap when `truncated`.
    let content: String
    let isError: Bool
    let truncated: Bool
    /// The result's full length in characters.
    let chars: Int

    private enum CodingKeys: String, CodingKey {
        case content, truncated, chars
        case isError = "is_error"
    }
}

/// One tool call of a turn, paired with its result.
struct RunToolCall: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let input: JSONValue
    /// The result's raw log row; nil until the result is logged.
    let logId: String?
    /// Nil until the tool's result is logged.
    let result: RunToolResult?

    private enum CodingKeys: String, CodingKey {
        case id, name, input, result
        case logId = "log_id"
    }
}

/// A message the agent received or sent, as an entry of a run.
struct RunMessageEntry: Decodable, Sendable, Hashable {
    /// Whether the agent sent the message or received it.
    enum Direction: String, Decodable, Sendable, Hashable {
        case sent
        case received
    }

    let ord: Int
    let at: Date
    let direction: Direction
    let message: RunMessage
}

/// One model turn, as an entry of a run.
struct RunTurn: Decodable, Sendable, Hashable {
    let ord: Int
    let at: Date
    let thinking: String?
    let text: String?
    let calls: [RunToolCall]
}

/// One entry of a run's timeline, ordered by `ord`.
enum RunEntry: Decodable, Sendable, Hashable, Identifiable {
    case message(RunMessageEntry)
    case turn(RunTurn)

    private enum CodingKeys: String, CodingKey {
        case type
    }

    init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
        switch type {
        case "message": self = .message(try RunMessageEntry(from: decoder))
        case "turn": self = .turn(try RunTurn(from: decoder))
        default: throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown run entry type: \(type)"))
        }
    }

    var ord: Int {
        switch self {
        case .message(let entry): entry.ord
        case .turn(let turn): turn.ord
        }
    }

    var id: Int { ord }
}

/// The keyset position after the last run of a page. Kept as sent, so the next page starts exactly there.
struct RunCursor: Decodable, Sendable, Hashable {
    let startedAt: String
    let id: String

    private enum CodingKeys: String, CodingKey {
        case id
        case startedAt = "started_at"
    }
}

/// GET /agents/:id/runs: one page, newest first; `nextBefore` is nil at the end.
struct RunPage: Decodable, Sendable {
    let runs: [RunSummary]
    let nextBefore: RunCursor?

    private enum CodingKeys: String, CodingKey {
        case runs
        case nextBefore = "next_before"
    }
}
/// GET /agents/:id/runs/:run_id: the run with its messages and model turns in order, and, while it runs, the step in flight
/// with all its thinking so far.
struct RunDetail: Decodable, Sendable {
    /// The running run's step in flight: its number, its whole thinking so far and when it began.
    struct InFlight: Decodable, Sendable, Hashable {
        let step: Int
        let thinking: String
        let startedAt: Date

        private enum CodingKeys: String, CodingKey {
            case step, thinking
            case startedAt = "started_at"
        }
    }

    let run: RunSummary
    let entries: [RunEntry]
    /// The step in flight while the run runs; nil otherwise.
    let inFlight: InFlight?

    private enum CodingKeys: String, CodingKey {
        case run, entries
        case inFlight = "in_flight"
    }
}
