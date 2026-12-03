import Foundation

/// ThreadRow is one row of a thread as it draws its held history: a message with what it needs for its rhythm (the message
/// before it on the same day, nil after a day's mark, and whether a work block sits between them), or a finished work block.
/// The running block is not a row: the live pill carries it.
enum ThreadRow: Identifiable, Equatable {
    case message(DurableMessage, previous: DurableMessage?, afterWork: Bool)
    case work(WorkBlock)

    /// The row's key, the item's own (ThreadItem.id).
    var id: String {
        switch self {
        case .message(let message, _, _): "m\(message.seq)"
        case .work(let block): block.id
        }
    }

    /// The rows of `items`, oldest first.
    static func rows(_ items: [ThreadItem]) -> [ThreadRow] {
        var rows: [ThreadRow] = []
        var previous: DurableMessage?
        for item in items {
            switch item {
            case .work(let block) where !block.running:
                rows.append(.work(block))
            case .message(let message) where message.conversational:
                let sameDay = previous.map { Calendar.current.isDate($0.createdAt, inSameDayAs: message.createdAt) } ?? false
                let afterWork = if case .work? = rows.last { true } else { false }
                rows.append(.message(message, previous: sameDay ? previous : nil, afterWork: afterWork))
                previous = message
            default:
                break
            }
        }
        return rows
    }
}
