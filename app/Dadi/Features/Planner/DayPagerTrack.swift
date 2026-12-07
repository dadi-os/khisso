import SwiftUI

/// DayPagerTrack is where the day pager is as a finger drags it: the day at its leading edge, the one coming in, and how far
/// between them it is. Only what moves with the swipe above the hours (the all-day strip) reads it.
@MainActor
@Observable
final class DayPagerTrack {
    private(set) var leading: Date?
    private(set) var trailing: Date?
    /// 0 with `leading` filling the page, towards 1 as `trailing` comes in.
    private(set) var fraction: CGFloat = 0

    /// Writes where the pager is, when it has moved.
    func set(leading: Date, trailing: Date?, fraction: CGFloat) {
        let snapped = abs(fraction) < 0.002 ? 0 : fraction
        guard self.leading != leading || self.trailing != trailing || abs(self.fraction - snapped) > 0.001 else { return }
        (self.leading, self.trailing, self.fraction) = (leading, trailing, snapped)
    }
}
