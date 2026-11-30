import Foundation
import CoreGraphics

/// A day's vertical time axis with its long free stretches folded: busy time keeps its true scale (so a plan's height is
/// its length and overlapping plans keep their lanes) while a free stretch of two and a half hours or more collapses to
/// one labelled band, so a light day reads as its plans and the room between them, not as hours of empty lines. A
/// stretch is kept open for 30 minutes beside each plan, and today's Now line keeps 45 minutes before it and 60 after,
/// so what is happening is never folded away.
struct TimeAxis: Equatable {
    /// One folded free stretch: the minutes the band replaces, and the whole free time it stands for.
    struct Fold: Equatable {
        let start: Int
        let end: Int
        /// The free minutes of the whole stretch, which the band names.
        let free: Int
    }

    /// The least free minutes that fold.
    static let minimumFree = 150
    /// Minutes kept open beside a plan.
    static let edge = 30
    /// Minutes kept before and after the Now line.
    static let nowBefore = 45
    static let nowAfter = 60

    let scale: CGFloat
    /// Space above the first minute.
    let inset: CGFloat
    /// The height of a folded band.
    let foldHeight: CGFloat
    let folds: [Fold]

    /// - Parameters:
    ///   - segments: the day's plans as segments.
    ///   - nowMinute: the minute of now on today; nil on another day.
    ///   - scale: points per minute of kept time.
    init(segments: [PlannerLayout.Segment], nowMinute: Int?, scale: CGFloat, inset: CGFloat, foldHeight: CGFloat = 44) {
        self.scale = scale
        self.inset = inset
        self.foldHeight = foldHeight
        var busy = segments.map { ($0.startMin, $0.drawnEndMin) }
        if let nowMinute { busy.append((max(0, nowMinute - Self.nowBefore), min(1440, nowMinute + Self.nowAfter))) }
        busy.sort { $0.0 < $1.0 }
        var free: [(Int, Int)] = []
        var reach = 0
        for (start, end) in busy {
            if start > reach { free.append((reach, start)) }
            reach = max(reach, end)
        }
        if reach < 1440 { free.append((reach, 1440)) }
        folds = free.compactMap { start, end in
            guard end - start >= Self.minimumFree else { return nil }
            return Fold(start: start == 0 ? 0 : start + Self.edge, end: end == 1440 ? 1440 : end - Self.edge, free: end - start)
        }
    }

    /// Where `minute` sits on the axis; a minute inside a fold sits at its band's top.
    func y(_ minute: Int) -> CGFloat {
        var y = inset
        var cursor = 0
        for fold in folds {
            if minute <= fold.start { break }
            y += CGFloat(fold.start - cursor) * scale
            cursor = fold.start
            if minute < fold.end { return y }
            y += foldHeight
            cursor = fold.end
        }
        return y + CGFloat(minute - cursor) * scale
    }

    /// The axis's full height, with its inset at both ends.
    var height: CGFloat { y(1440) + inset }

    /// True when `minute` lies inside a folded band, where no hour line is drawn.
    func isFolded(_ minute: Int) -> Bool {
        folds.contains { $0.start < minute && minute < $0.end }
    }

    /// True when a free stretch of `start` to `end` has a band, which then names its time.
    func folds(_ start: Int, _ end: Int) -> Bool {
        folds.contains { $0.start >= start && $0.end <= end }
    }
}
