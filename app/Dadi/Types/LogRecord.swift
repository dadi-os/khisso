import Foundation

/// What a log row records.
enum LogEvent: String, Decodable, Sendable, Hashable {
    case response
    case toolResult = "tool_result"
}

/// One durable log row from GET /agents/:id/logs/:log_id. Decoded verbatim
/// (`ServiceJSON.verbatim`), since payload keys are the agent's own and must
/// not be camel-cased.
struct LogRecord: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let agentId: String
    let event: LogEvent
    let payload: [String: JSONValue]
    /// The wake that wrote the row; nil for rows from before wake ids.
    let wakeId: String?
    let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, event, payload
        case agentId = "agent_id"
        case wakeId = "wake_id"
        case createdAt = "created_at"
    }
}


/// GET /agents/:id/logs/:log_id.
struct LogResponse: Decodable, Sendable {
    let log: LogRecord
}
