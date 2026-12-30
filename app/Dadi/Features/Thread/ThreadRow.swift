import Foundation

/// ThreadRow is one row of a thread, complete before it is drawn: a day's mark, a message with its text already parsed
/// into blocks and its place in the thread's rhythm (``ThreadSpacing``) already worked out, or a finished work block. The
/// thread draws rows and nothing else, so a row's height is final the first time it is laid out. The block the live pill
/// carries (the running one, or the one a waiting agent ended with) is not a row.
enum ThreadRow: Identifiable, Equatable, Sendable {
    /// A day's heading; `first` at the top of the held history, where nothing is above it.
    case day(Date, first: Bool)
    case message(Message)
    case work(WorkBlock)

    /// A message as its row draws it.
    struct Message: Equatable, Sendable {
        let message: DurableMessage
        /// The box links the owner's message opens with, and the message it quotes.
        var links: [FileLink] = []
        var quote: String?
        /// The message's own words, parsed.
        let blocks: [MessageBlock]
        /// How an agent message opens (its time, alone or on the separator line); nil for the owner's bubbles.
        var opening: ThreadSpacing.Opening?
        /// The space above the row.
        var above: CGFloat = ThreadSpacing.gap
    }

    /// The row's key: the day, or the message's own (ThreadItem.id).
    var id: String {
        switch self {
        case .day(let date, _): "d\(Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970))"
        case .message(let row): "m\(row.message.seq)"
        case .work(let block): block.id
        }
    }

    /// Whether the row is a message.
    var isMessage: Bool {
        if case .message = self { true } else { false }
    }

    /// What `message` shows apart from its links and quote: the owner's words after them, an agent's whole text.
    static func parts(_ message: DurableMessage) -> (links: [FileLink], quote: String?, text: String) {
        guard message.fromUser else { return ([], nil, message.content) }
        let reply = ReplyQuote(message.content)
        let opening = FileLink.leading(in: reply.body)
        return (opening.links, reply.quote, opening.rest)
    }

    /// The texts of `items` to parse, each under its message's key in `agentId`'s thread.
    static func texts(_ items: [ThreadItem], agentId: String) -> [MessageCache.Entry] {
        items.compactMap { item in
            guard case .message(let message) = item, message.conversational else { return nil }
            return MessageCache.Entry(key: "\(agentId)/\(message.seq)", source: parts(message).text, breaks: message.fromUser)
        }
    }

    /// The rows of `items`, oldest first: each conversational message, a day's mark before the first of each day, each
    /// message's rhythm after the one before it, and each finished work block but the one the live pill carries (`carried`).
    /// `blocks` gives a message's parsed words.
    static func rows(_ items: [ThreadItem], carried: String? = nil, blocks: (DurableMessage, String) -> [MessageBlock]) -> [ThreadRow] {
        var rows: [ThreadRow] = []
        var previous: DurableMessage?
        var afterWork = false
        for item in items {
            guard case .message(let message) = item, message.conversational else {
                if case .work(let block) = item, !block.running, block.id != carried {
                    rows.append(.work(block))
                    afterWork = true
                }
                continue
            }
            let sameDay = previous.map { Calendar.current.isDate($0.createdAt, inSameDayAs: message.createdAt) } ?? false
            if !sameDay { rows.append(.day(message.createdAt, first: previous == nil)) }
            let before = sameDay ? previous : nil
            let parts = parts(message)
            rows.append(.message(Message(message: message, links: parts.links, quote: parts.quote, blocks: blocks(message, parts.text),
                                         opening: ThreadSpacing.opening(of: message, after: afterWork ? nil : before), above: ThreadSpacing.above(message, after: before))))
            previous = message
            afterWork = false
        }
        return rows
    }

    /// The rows of `items` in `agentId`'s thread, once every message in them is parsed (off the main thread, and only the
    /// ones not parsed before).
    @MainActor
    static func build(_ items: [ThreadItem], agentId: String, carried: String? = nil) async -> [ThreadRow] {
        await MessageCache.shared.prepare(texts(items, agentId: agentId))
        return rows(items, carried: carried) { message, text in MessageCache.shared.blocks("\(agentId)/\(message.seq)", text) ?? [] }
    }
}
