import SwiftUI

/// PresenceGridLayout lays the Now grid's tiles (and Ghar's device cards) in rows of `columns`, each row as tall as its tallest tile (names wrap, so rows
/// differ), the last row centred. Custom because LazyVGrid cannot centre a short last row or animate tiles to new columns; being a
/// Layout, a change of columns or of tiles animates every tile to its new place.
struct PresenceGridLayout: Layout {
    /// How many tiles a row holds.
    let columns: Int
    var hSpacing: CGFloat = Spacing.x3
    var vSpacing: CGFloat = Spacing.x6

    /// How far a tile's content sits inside its HoldCell card: the card that rises under a finger and lifts with the menu.
    static let cellInsets = EdgeInsets(top: Spacing.x2, leading: Spacing.x3, bottom: Spacing.x2, trailing: Spacing.x3)

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 400
        let rows = rowHeights(width: w, subviews: subviews)
        return CGSize(width: w, height: rows.reduce(0, +) + vSpacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cw = cellWidth(bounds.width)
        let heights = rowHeights(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (r, start) in stride(from: 0, to: subviews.count, by: columns).enumerated() {
            let row = subviews[start..<min(start + columns, subviews.count)]
            let used = CGFloat(row.count) * cw + CGFloat(row.count - 1) * hSpacing
            var x = bounds.minX + (bounds.width - used) / 2
            for v in row {
                v.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: cw, height: heights[r]))
                x += cw + hSpacing
            }
            y += heights[r] + vSpacing
        }
    }

    private func cellWidth(_ width: CGFloat) -> CGFloat { (width - hSpacing * CGFloat(columns - 1)) / CGFloat(columns) }

    private func rowHeights(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        let cw = cellWidth(width)
        return stride(from: 0, to: subviews.count, by: columns).map { start in
            subviews[start..<min(start + columns, subviews.count)].map { $0.sizeThatFits(ProposedViewSize(width: cw, height: nil)).height }.max() ?? 0
        }
    }

    /// The grid for `count` live agents in `width`: few agents get large tiles, many get smaller ones in more columns; at
    /// accessibility text sizes one column fewer, so full names keep room.
    static func plan(count: Int, width: CGFloat, large: Bool) -> (columns: Int, side: CGFloat) {
        let target: CGFloat = switch count {
        case 0, 1: 116
        case 2: 104
        case 3: 88
        case 4: 96
        case 5, 6: 80
        case 7, 8: 66
        case 9: 72
        case 10...12: 58
        default: 50
        }
        let byCount = switch count { case 0, 1: 1; case 2, 4: 2; case 3, 5...9: 3; case 10...12: 4; default: 5 }
        let room: CGFloat = 1.6
        // a phone held upright keeps the count's columns, so full names have room; a wide pane adds columns
        var cols = min(max(1, count), byCount)
        if width > 560 {
            // fewest rows that fit, then the fewest columns for that many rows, so 6 sit in one row and 12 in two of six
            let fit = max(byCount, Int((width + Spacing.x3) / (target * 1.3 + Spacing.x3)))
            let rows = Int((Double(count) / Double(max(1, fit))).rounded(.up))
            cols = min(max(1, count), Int((Double(count) / Double(max(1, rows))).rounded(.up)))
        }
        if large { cols = max(1, cols - 1) }
        let cell = (width - Spacing.x3 * CGFloat(cols - 1)) / CGFloat(cols)
        return (cols, min(target, cell / room))
    }
}
