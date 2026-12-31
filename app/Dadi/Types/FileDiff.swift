import Foundation

/// FileDiff is what changed between two texts, by line: what "what changed" shows when a save was refused (the box's
/// version against the edits) or after a helper's change was followed. Long runs of unchanged lines fold to a gap, so a
/// phone shows the changes and a little around them.
enum FileDiff {
    /// One row of the comparison.
    enum Row: Equatable, Sendable {
        /// A line both hold.
        case same(String)
        /// A line only the old side holds.
        case gone(String)
        /// A line only the new side holds.
        case added(String)
        /// This many unchanged lines, folded.
        case gap(Int)
    }

    /// The unchanged lines kept on each side of a change.
    static let context = 2

    /// The rows from `old` to `new`; empty when they are the same.
    static func rows(old: String, new: String) -> [Row] {
        let before = lines(old), after = lines(new)
        let difference = after.difference(from: before)
        guard !difference.isEmpty else { return [] }
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var out: [Row] = []
        var (i, j) = (0, 0)
        while i < before.count || j < after.count {
            if i < before.count, removed.contains(i) {
                out.append(.gone(before[i]))
                i += 1
            } else if j < after.count, inserted.contains(j) {
                out.append(.added(after[j]))
                j += 1
            } else {
                out.append(.same(after[j]))
                (i, j) = (i + 1, j + 1)
            }
        }
        return folded(out)
    }

    private static func lines(_ text: String) -> [String] {
        var split = text.components(separatedBy: "\n")
        if split.last == "" { split.removeLast() }
        return split
    }

    /// Replaces each run of unchanged rows farther than `context` from any change with one gap.
    private static func folded(_ rows: [Row]) -> [Row] {
        func changed(_ row: Row) -> Bool { if case .same = row { false } else { true } }
        var keep = [Bool](repeating: false, count: rows.count)
        for index in rows.indices where changed(rows[index]) {
            for near in max(0, index - context)...min(rows.count - 1, index + context) { keep[near] = true }
        }
        var out: [Row] = []
        var hidden = 0
        for index in rows.indices {
            if keep[index] {
                if hidden > 0 { out.append(.gap(hidden)) }
                hidden = 0
                out.append(rows[index])
            } else {
                hidden += 1
            }
        }
        if hidden > 0 { out.append(.gap(hidden)) }
        return out
    }
}
