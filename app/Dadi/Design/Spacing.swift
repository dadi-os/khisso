import SwiftUI

/// The 4 pt spacing scale: every padding and stack gap is a multiple of four, named by how many (`x3` is 12 pt). A gap of
/// 1 to 3 pt is an optical nudge and stays a literal; a layout offset past 32 pt is a metric of its screen, not spacing.
enum Spacing {
    static let x1: CGFloat = 4
    static let x2: CGFloat = 8
    static let x3: CGFloat = 12
    static let x4: CGFloat = 16
    static let x5: CGFloat = 20
    static let x6: CGFloat = 24
    static let x7: CGFloat = 28
    static let x8: CGFloat = 32

    /// The token for `points`, rounding an off-scale value down to the scale.
    static func token(for points: Int) -> String? {
        guard (4...32).contains(points) else { return nil }
        return "Spacing.x\(points / 4)"
    }
}
