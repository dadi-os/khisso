import SwiftUI

/// TimelineMetrics is the timeline's measure: how tall an hour is at the reader's scale and text size, where a minute sits,
/// and the width of the hour gutter.
struct TimelineMetrics: Equatable {
    /// Points to the hour until the owner pinches: compact, most of a day on one screen.
    static let defaultHour: CGFloat = 44
    /// The scale's range at the default text size: from a whole day on one screen to a quarter hour that reads comfortably.
    static let range: ClosedRange<CGFloat> = 26...132
    /// The least height a block is drawn at, so its title fits and it can be tapped.
    static let minimumBlock: CGFloat = 20
    /// How much one step of the VoiceOver adjustment changes the scale.
    static let step: CGFloat = 1.3
    /// Width of the hour-label gutter.
    static let gutter: CGFloat = 56
    /// Space above midnight and below the last hour.
    static let pad: CGFloat = 12

    /// Points to the hour.
    let hour: CGFloat

    /// The measure at `size` with `base` points to the hour at the default text size: the hour grows with the text so a
    /// block's lines still fit.
    init(size: DynamicTypeSize, base: CGFloat = TimelineMetrics.defaultHour) {
        hour = base * TitleFit.lineScale(size: size)
    }

    /// `base` held inside the scale's range.
    static func clamped(_ base: CGFloat) -> CGFloat {
        min(max(base, range.lowerBound), range.upperBound)
    }

    /// The least minutes a block is drawn for at this scale, so a short plan keeps its title and its lane.
    var minimumMinutes: Int { Int((Self.minimumBlock / hour * 60).rounded(.up)) }

    /// The minute, with its fraction, at `y`.
    func minute(at y: CGFloat) -> CGFloat { (y - Self.pad) * 60 / hour }

    /// Where `minute` after midnight sits.
    func y(_ minute: Int) -> CGFloat { Self.pad + CGFloat(minute) * hour / 60 }

    /// The scroll offset that keeps `minute` at `y` in the window.
    func offset(keeping minute: CGFloat, at y: CGFloat) -> CGFloat {
        max(0, Self.pad + minute * hour / 60 - y)
    }

    /// The whole day's height.
    var height: CGFloat { y(1440) + Self.pad }

    /// The scroll offset that puts `minute` a third of the way down a window `viewport` tall; the scroll view stops it at its end.
    func offset(showing minute: Int, viewport: CGFloat) -> CGFloat {
        max(0, y(minute) - viewport / 3)
    }
}
