import Foundation

/// ThreadSpacing is the even rhythm of a thread (the round 2 separation, Ankur's even-gap change): every block, an agent
/// message or one of Ankur's bubbles with its time, has the same gap above and below it, and an agent message that follows
/// another opens with its time on a fading line set midway between the two, the same gap on each side. Two agent one-liners
/// less than two minutes apart close up to the burst gap, so a run of quick replies still reads as a chat.
enum ThreadSpacing {
    /// The gap between two blocks, and on each side of a separator.
    static let gap: CGFloat = Spacing.x5
    /// The gap in a burst of agent one-liners.
    static let burst: CGFloat = Spacing.x3
    /// The gap between two run rows in a row: runs read as one tight group, with the block gap only around it.
    static let runs: CGFloat = Spacing.x1
    /// The space under the newest message, inside the scroll content so scrolling to the end lands with it: a little more
    /// than the gap, so the last line clears the composer or the dock (the thread adds the chip's height while it shows).
    static let end: CGFloat = Spacing.x7
    /// The longest line of the separator.
    static let lineLength: CGFloat = 320

    /// How an agent message opens: its time alone (after Ankur's bubble, a day's mark or at the thread's start), or its time on
    /// the fading line; either way the row has the same gap below it as above, as every opener does.
    enum Opening: Equatable {
        case time
        case line(gap: CGFloat)
    }

    /// How `message` opens after `previous` (nil after a day's mark); nil for Ankur's bubbles, which keep their time under them.
    static func opening(of message: DurableMessage, after previous: DurableMessage?) -> Opening? {
        guard !message.fromUser else { return nil }
        guard let previous, !previous.fromUser else { return .time }
        return .line(gap: above(message, after: previous))
    }

    /// The space above `message`'s block: the burst gap between agent one-liners less than two minutes apart, else the gap.
    static func above(_ message: DurableMessage, after previous: DurableMessage?) -> CGFloat {
        guard let previous, !message.fromUser, !previous.fromUser, isOneLiner(message.content), isOneLiner(previous.content),
              abs(message.createdAt.timeIntervalSince(previous.createdAt)) <= 120 else { return gap }
        return burst
    }

    /// Whether `markdown` is one short paragraph: one line of at most 80 characters that opens no list, heading, code, table or
    /// quote. A rule on the text, not a measured layout, so it is the same on every client.
    static func isOneLiner(_ markdown: String) -> Bool {
        let text = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 80, !text.contains("\n") else { return false }
        let blocks = ["#", "- ", "* ", "+ ", ">", "|", "```", "$$"]
        if blocks.contains(where: text.hasPrefix) { return false }
        return text.firstMatch(of: /^\d+[.)]\s/) == nil
    }
}
