import Foundation

/// A tool call's result inside a work block.
struct WorkToolResult: Decodable, Sendable, Hashable {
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

/// One tool call of a turn, paired with its result (`yield` is never served).
struct WorkToolCall: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let input: JSONValue
    /// The result's raw log row; nil until the result is logged.
    let logId: String?
    /// Nil until the tool's result is logged.
    let result: WorkToolResult?

    private enum CodingKeys: String, CodingKey {
        case id, name, input, result
        case logId = "log_id"
    }
}

/// One model turn of a block: what it thought, said and called.
struct WorkTurn: Decodable, Sendable, Hashable {
    let ord: Int
    let at: Date
    let thinking: String?
    let text: String?
    let calls: [WorkToolCall]
}

/// Something that reached the agent in a block that is not a thread message (another agent's message, a reminder firing,
/// Hath's notice). Decoded as served; the thread does not show it.
struct WorkMessage: Decodable, Sendable, Hashable {
    let ord: Int
    let at: Date
}

/// One entry of a block, ordered by `ord`.
enum WorkEntry: Decodable, Sendable, Hashable, Identifiable {
    case turn(WorkTurn)
    case message(WorkMessage)

    private enum CodingKeys: String, CodingKey {
        case type
    }

    init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
        switch type {
        case "turn": self = .turn(try WorkTurn(from: decoder))
        case "message": self = .message(try WorkMessage(from: decoder))
        default: throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown work entry type: \(type)"))
        }
    }

    var ord: Int {
        switch self {
        case .turn(let turn): turn.ord
        case .message(let message): message.ord
        }
    }

    /// When the entry happened.
    var at: Date {
        switch self {
        case .turn(let turn): turn.at
        case .message(let message): message.at
        }
    }

    var id: Int { ord }
}

/// GET /agents/:id/work/:work_id: a page of a block's newest entries before a cursor, oldest first; the `ord` to pass for the
/// page before it (nil when this page reaches the first entry); and, while the block runs, the model call in flight with all
/// its thinking so far.
struct WorkPage: Decodable, Sendable {
    /// The model call in flight: its step, its whole thinking so far and when it began.
    struct InFlight: Decodable, Sendable, Hashable {
        let step: Int
        let thinking: String
        let startedAt: Date

        private enum CodingKeys: String, CodingKey {
            case step, thinking
            case startedAt = "started_at"
        }
    }

    let entries: [WorkEntry]
    let nextBefore: Int?
    let inFlight: InFlight?

    private enum CodingKeys: String, CodingKey {
        case entries
        case nextBefore = "next_before"
        case inFlight = "in_flight"
    }
}
