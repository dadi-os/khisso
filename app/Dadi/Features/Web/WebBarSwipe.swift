import SwiftUI

/// What a swipe on the viewer's island means: left or right moves along the workspace's tabs, down dismisses the popover back
/// to the screen under it. Reading it is separate from drawing it so the choice of axis and distance is tested.
enum WebBarSwipe: Equatable {
    case next, previous, dismiss

    /// The least distance, in points, a drag travels to count as a swipe.
    static let reach: CGFloat = 40

    /// The swipe a drag of `translation` makes; nil while it is too short, or an upward drag.
    static func read(_ translation: CGSize) -> WebBarSwipe? {
        let across = abs(translation.width), down = translation.height
        if abs(down) > across { return down >= reach ? .dismiss : nil }
        guard across >= reach else { return nil }
        return translation.width < 0 ? .next : .previous
    }
}
