import Foundation

/// ThreadRow is one row of a thread as it draws its held history: a message with what it needs for its rhythm (the message
/// before it on the same day, nil after a day's mark, and whether a work block sits between them), or a finished work block.
/// The block the live pill carries (the running one, or the one a waiting agent ended with) is not a row.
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

    /// The rows of `items`, oldest first, without the running block or the one the live pill carries (`carried`).
    static func rows(_ items: [ThreadItem], carried: String? = nil) -> [ThreadRow] {
        var rows: [ThreadRow] = []
        var previous: DurableMessage?
        for item in items {
            switch item {
            case .work(let block) where !block.running && block.id != carried:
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
