import Foundation

/// What the agent's newest message to Ankur leaves open, above everything else on the sheet: it is parked on his
/// answer, or blocked.
struct Standing: Equatable, Sendable {
    /// How a standing reads: waiting on an answer, or blocked.
    enum Kind: Equatable, Sendable {
        case needsInput, blocked
    }

    let kind: Kind
    let seq: Int
    let content: String
    let at: Date

    /// The standing a message leaves, nil for `done`, no status, or any other.
    private static func standing(_ status: MessageStatus?, seq: Int, content: String, at: Date) -> Standing? {
        switch status {
        case .needsInput: Standing(kind: .needsInput, seq: seq, content: content, at: at)
        case .blocked: Standing(kind: .blocked, seq: seq, content: content, at: at)
        case .done, nil: nil
        }
    }

    /// What the agent's newest human-thread message leaves open. A newer message from Ankur settles it. Read from
    /// the thread when Hath's thread route carries `status`; otherwise from the human messages in `wakes` (newest
    /// first), where the wake routes do carry it: the first one found, sent to Ankur or received from him, decides.
    static func of(messages: [DurableMessage], wakes: [WakeDetail]) -> Standing? {
        let human = messages.filter { $0.kind != .notice && $0.kind != .utterance }
        if let newest = human.max(by: { $0.seq < $1.seq }), newest.status != nil {
            return newest.fromUser ? nil : standing(newest.status, seq: newest.seq, content: newest.content, at: newest.createdAt)
        }
        for detail in wakes {
            for entry in detail.entries.reversed() {
                guard case .message(let entry) = entry, entry.message.kind == .message else { continue }
                let message = entry.message
                if message.fromAgentId == nil { return nil }
                if message.toAgentId == nil {
                    return standing(message.status, seq: message.seq, content: message.content, at: message.createdAt)
                }
            }
        }
        return nil
    }
}
