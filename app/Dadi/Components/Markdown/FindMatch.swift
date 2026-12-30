import SwiftUI

/// FindMatch is one place a search's words stand: the unit that holds it (a document's block, a file's line) and which
/// of the unit's occurrences it is, counted from 0 in reading order. A search counts and steps through these, so a block
/// with three occurrences is three matches.
struct FindMatch: Hashable, Sendable {
    /// The block's id or the line's number.
    let unit: Int
    /// Which of the unit's occurrences, from 0.
    let index: Int

    /// How many times `query` stands in `text`, case and accents ignored, without overlap.
    static func count(of query: String, in text: String) -> Int {
        guard !query.isEmpty else { return 0 }
        var count = 0
        var from = text.startIndex
        while from < text.endIndex, let found = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: from..<text.endIndex) {
            count += 1
            from = found.upperBound
        }
        return count
    }

    /// Every occurrence of `query` in `blocks`, in reading order.
    static func all(in blocks: [MessageBlock], for query: String) -> [FindMatch] {
        blocks.flatMap { block in (0..<block.pieces.reduce(0) { $0 + count(of: query, in: $1) }).map { FindMatch(unit: block.id, index: $0) } }
    }

    /// `text` with every occurrence of `query` washed in sage, and the one numbered `current` (counted from 0 in this
    /// text) in the stronger wash of the match a search is on, its letters in a dark ink that reads on it in light and dark.
    static func washed(_ text: AttributedString, _ query: String, current: Int? = nil) -> AttributedString {
        guard !query.isEmpty else { return text }
        var out = text
        var from = out.startIndex
        var index = 0
        while from < out.endIndex, let found = out[from...].range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
            if index == current {
                out[found].backgroundColor = Color.foundWash
                out[found].foregroundColor = Color.foundInk
            } else {
                out[found].backgroundColor = Color.sage.opacity(0.3)
            }
            index += 1
            from = found.upperBound
        }
        return out
    }
}
