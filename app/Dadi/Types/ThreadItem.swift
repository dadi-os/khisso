import Foundation

/// One item of an agent's thread as GET /agents/:id/thread serves it (hath docs/thread-api.md): a message between the owner and the
/// agent, or a block of the agent's work between two of them. Hath does the grouping; the app renders the list.
enum ThreadItem: Decodable, Sendable, Hashable, Identifiable {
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

    /// The item's key in the thread (hath docs/thread-api.md, Holding pages): a message by its seq, a block by its id.
    var id: String {
        switch self {
        case .message(let message): "m\(message.seq)"
        case .work(let block): block.id
        }
    }

    /// Where the item sits in the thread: a message at its seq, the block that follows it half a step after, `work-start`
    /// before every message.
    var place: Double {
        switch self {
        case .message(let message): Double(message.seq)
        case .work(let block): block.after.map { Double($0) + 0.5 } ?? -.infinity
        }
    }
}

/// GET /agents/:id/thread: a page of the thread, oldest first within it, and the opaque cursor to the page before it (nil on
/// the oldest page).
struct ThreadPage: Decodable, Sendable {
    let items: [ThreadItem]
    let nextBefore: String?

    private enum CodingKeys: String, CodingKey {
        case items
        case nextBefore = "next_before"
    }

    init(items: [ThreadItem], nextBefore: String?) {
        self.items = items
        self.nextBefore = nextBefore
    }

    /// The block the agent works in now, if this page holds it.
    var running: WorkBlock? {
        items.lazy.compactMap { if case .work(let block) = $0, block.running { block } else { nil } }.first
    }
}
