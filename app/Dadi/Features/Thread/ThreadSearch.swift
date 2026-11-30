import Foundation

/// Search in a thread: which messages hold the words, and where a repeated search goes next.
enum ThreadSearch {
    /// The seqs of the messages whose text holds `query` (ignoring case and accents), oldest first; empty for a blank query.
    static func matches(in messages: [DurableMessage], for query: String) -> [Int] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return [] }
        return messages.filter { plainText($0.content).range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil }.map(\.seq)
    }

    /// The match a search lands on after `current` (nil at the start): the newest first, then each older one, wrapping to
    /// the newest after the oldest.
    static func next(after current: Int?, in matches: [Int]) -> Int? {
        guard let newest = matches.last else { return nil }
        guard let current, let index = matches.firstIndex(of: current) else { return newest }
        return index > 0 ? matches[index - 1] : newest
    }
}

extension ThreadSearch {
    /// The match `delta` steps from `current` (negative is older), wrapping at either end; the newest when there is none.
    static func step(from current: Int?, in matches: [Int], by delta: Int) -> Int? {
        guard !matches.isEmpty else { return nil }
        guard let current, let index = matches.firstIndex(of: current) else { return matches.last }
        return matches[(index + delta % matches.count + matches.count) % matches.count]
    }

    /// The seq of the first message from the agent after `readSeq`, which is where an unread run begins; nil when none.
    static func firstUnread(in messages: [DurableMessage], after readSeq: Int) -> Int? {
        messages.first { !$0.fromUser && $0.seq > readSeq }?.seq
    }
}
