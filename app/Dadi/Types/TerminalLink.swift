import Foundation

/// TerminalLink finds the link under a tapped cell of a terminal. Only an address that spells its scheme counts
/// (`https://`, `http://`, `file://`), since a shell's output is full of names that merely look like hosts (`drag.ts`,
/// `build.sh`). An address that ran past the right edge is read across the rows it wrapped onto.
enum TerminalLink {
    /// The link at `col` of row `row`, or nil when the cell is not part of one.
    /// - Parameters:
    ///   - lines: the screen's rows as text, trailing blanks trimmed.
    ///   - wrapped: the rows whose text ran on into the next row (a row that merely ends at the edge is not one).
    static func at(row: Int, col: Int, lines: [String], wrapped: Set<Int>) -> URL? {
        guard lines.indices.contains(row), col >= 0 else { return nil }
        var first = row
        while first > 0, wrapped.contains(first - 1) { first -= 1 }
        var last = row
        while last < lines.count - 1, wrapped.contains(last) { last += 1 }
        let text = lines[first...last].joined()
        let tapped = lines[first..<row].reduce(0) { $0 + $1.count } + col
        for match in text.matches(of: /(?:https?|file):\/\/[^\s<>"'`]+/) {
            var address = text[match.range]
            while let end = address.last, ".,;:!?)]}".contains(end) { address = address.dropLast() }
            let start = text.distance(from: text.startIndex, to: address.startIndex)
            if (start..<start + address.count).contains(tapped) { return URL(string: String(address)) }
        }
        return nil
    }
}
