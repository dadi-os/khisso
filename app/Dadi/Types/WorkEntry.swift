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

/// Something that reached the agent in a block that is not a thread message: another agent's message, a reminder firing,
/// one of Hath's reports.
struct WorkArrival: Decodable, Sendable, Hashable {
    let ord: Int
    let at: Date
    let message: DurableMessage
}

/// Where the agent's work stopped on an error (a failed model call, or a Hath restart that cut it).
struct WorkFailure: Decodable, Sendable, Hashable {
    let ord: Int
    let at: Date
}

/// One entry of a block, ordered by `ord` from 0 in the block.
enum WorkEntry: Decodable, Sendable, Hashable, Identifiable {
    case turn(WorkTurn)
    case arrival(WorkArrival)
    case failure(WorkFailure)

    private enum CodingKeys: String, CodingKey {
        case type
    }

    init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
        switch type {
        case "turn": self = .turn(try WorkTurn(from: decoder))
        case "message": self = .arrival(try WorkArrival(from: decoder))
        case "failure": self = .failure(try WorkFailure(from: decoder))
        default: throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown work entry type: \(type)"))
        }
    }

    var ord: Int {
        switch self {
        case .turn(let turn): turn.ord
        case .arrival(let arrival): arrival.ord
        case .failure(let failure): failure.ord
        }
    }

    /// When the entry happened.
    var at: Date {
        switch self {
        case .turn(let turn): turn.at
        case .arrival(let arrival): arrival.at
        case .failure(let failure): failure.at
        }
    }

    var id: Int { ord }
}

/// The model call the agent has out on its running block: its step, its summarized thinking so far and when it began.
struct WorkInFlight: Decodable, Sendable, Hashable {
    let step: Int
    let thinking: String
    let startedAt: Date

    private enum CodingKeys: String, CodingKey {
        case step, thinking
        case startedAt = "started_at"
    }
}
