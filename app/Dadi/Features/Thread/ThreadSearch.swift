import Foundation

/// Search in a thread: which messages hold the words, and where a repeated search goes next.
enum ThreadSearch {
    /// One place a thread's search found its words: the message, and the occurrence inside its blocks.
    struct Match: Hashable {
        let seq: Int
        let at: FindMatch
    }

    /// Every occurrence of `query` (ignoring case and accents) in the words `messages` are drawn from, oldest first and in
    /// reading order inside a message; empty for a blank query. `blocks` gives a message's parsed words.
    static func matches(in messages: [DurableMessage], for query: String, blocks: (DurableMessage) -> [MessageBlock]) -> [Match] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return [] }
        return messages.flatMap { message in FindMatch.all(in: blocks(message), for: words).map { Match(seq: message.seq, at: $0) } }
    }

    /// The match a search lands on after `current` (nil at the start): the newest first, then each older one, wrapping to
    /// the newest after the oldest.
    static func next<Match: Equatable>(after current: Match?, in matches: [Match]) -> Match? {
        guard let newest = matches.last else { return nil }
        guard let current, let index = matches.firstIndex(of: current) else { return newest }
        return index > 0 ? matches[index - 1] : newest
    }
}

extension ThreadSearch {
    /// The match `delta` steps from `current` (negative is older), wrapping at either end; the newest when there is none.
    static func step<Match: Equatable>(from current: Match?, in matches: [Match], by delta: Int) -> Match? {
        guard !matches.isEmpty else { return nil }
        guard let current, let index = matches.firstIndex(of: current) else { return matches.last }
        return matches[(index + delta % matches.count + matches.count) % matches.count]
    }

    /// The seq of the first message from the agent after `readSeq`, which is where an unread run begins; nil when none.
    static func firstUnread(in messages: [DurableMessage], after readSeq: Int) -> Int? {
        messages.first { !$0.fromUser && $0.seq > readSeq }?.seq
    }
}
