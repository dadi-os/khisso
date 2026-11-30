import SwiftUI

/// Thaali's processing mark: three dots flowing left to right, each swelling in
/// at the left, drifting right, then dipping and fading off the end to come
/// back at the start. Reduced motion holds them still mid-flow.
struct ProcessingMark: View {
    /// How much larger than thaali's 25 × 14 mark to draw it.
    var scale: CGFloat = 1
    @ReducedMotion private var reduceMotion

    static let size = CGSize(width: 25, height: 14)
    static let dot: CGFloat = 4
    /// One pass of a dot across the mark, in milliseconds.
    static let flow: Double = 1500

    /// Where dot `index` (of three) is `ms` into the flow of a mark `box` wide and high: its center, scale
    /// and opacity.
    static func pose(_ index: Int, ms: Double, in box: CGSize = size) -> (center: CGPoint, scale: CGFloat, opacity: Double) {
        let p = (ms / flow + Double(index) / 3).truncatingRemainder(dividingBy: 1)
        let rise = sin(.pi * p)
        let drop = p > 0.72 ? pow((p - 0.72) / 0.28, 2) : 0
        return (CGPoint(x: 2 + p * (box.width - 4), y: box.height / 2 + drop * 4), 0.55 + 0.45 * rise, rise)
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let ms = reduceMotion ? Self.flow * 0.3 : context.date.timeIntervalSinceReferenceDate * 1000
            Canvas { canvas, _ in
                canvas.scaleBy(x: scale, y: scale)
                for index in 0..<3 {
                    let pose = Self.pose(index, ms: ms)
                    let r = Self.dot / 2 * pose.scale
                    canvas.fill(
                        Circle().path(in: CGRect(x: pose.center.x - r, y: pose.center.y - r, width: r * 2, height: r * 2)),
                        with: .color(.sageDeep.opacity(pose.opacity))
                    )
                }
            }
        }
        .frame(width: Self.size.width * scale, height: Self.size.height * scale)
        .accessibilityHidden(true)
    }
}
