import Foundation

/// One item of an agent's thread as GET /agents/:id/thread serves it (hath docs/thread-api.md): a message between Ankur and the
/// agent, or a block of the agent's work between two of them. Hath does the grouping; the app renders the list.
enum ThreadItem: Decodable, Sendable, Hashable {
    case message(DurableMessage)
    case work(WorkBlock)

    private enum CodingKeys: String, CodingKey {
        case type, message
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "message": self = .message(try c.decode(DurableMessage.self, forKey: .message))
        case "work": self = .work(try WorkBlock(from: decoder))
        default: throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "unknown thread item type: \(type)")
        }
    }
}

/// GET /agents/:id/thread: a page of the thread, oldest first within it, and the opaque cursor to the page before it (nil on
/// the oldest page).
struct ThreadPage: Decodable, Sendable {
    let items: [ThreadItem]
    let nextBefore: String?
}
