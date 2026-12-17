import SwiftUI

/// Thaali's processing mark: three dots flowing left to right, each swelling in
/// at the left, drifting right, then dipping and fading off the end to come
/// back at the start. `parked` brings them to rest evenly on the line, a little quieter (the mark of a waiting agent):
/// they glide there over `park` as the flow slows, and glide back into the flow when the wait ends, so working and
/// waiting are one mark. Reduced motion holds them still, mid-flow or parked, and changes between the two at once.
struct ProcessingMark: View {
    /// How much larger than thaali's 25 × 14 mark to draw it.
    var scale: CGFloat = 1
    /// True while the agent waits: the dots rest on the line.
    var parked = false
    @ReducedMotion private var reduceMotion
    @State private var clock = Clock()
    /// True once the dots have come to rest, so nothing is drawn per frame while they stay there.
    @State private var resting = false

    static let size = CGSize(width: 25, height: 14)
    static let dot: CGFloat = 4
    /// One pass of a dot across the mark, in milliseconds.
    static let flow: Double = 1500

    /// How long the dots take to glide between flowing and parked, in milliseconds.
    static let park: Double = 420

    /// A dot's place, size and strength.
    typealias Pose = (center: CGPoint, scale: CGFloat, opacity: Double)

    /// Where dot `index` (of three) is `ms` into the flow of a mark `box` wide and high, `park` of the way (0 flowing, 1
    /// parked, eased) to its rest: its center, scale and opacity.
    static func pose(_ index: Int, ms: Double, park: Double = 0, in box: CGSize = size) -> Pose {
        let p = (ms / flow + Double(index) / 3).truncatingRemainder(dividingBy: 1)
        let rise = sin(.pi * p)
        let drop = p > 0.72 ? pow((p - 0.72) / 0.28, 2) : 0
        let flowing: Pose = (CGPoint(x: 2 + p * (box.width - 4), y: box.height / 2 + drop * 4), 0.55 + 0.45 * rise, rise)
        guard park > 0 else { return flowing }
        let rest = rest(index, in: box)
        let k = min(1, park) * min(1, park) * (3 - 2 * min(1, park))
        return (CGPoint(x: flowing.center.x + (rest.center.x - flowing.center.x) * k, y: flowing.center.y + (rest.center.y - flowing.center.y) * k),
                flowing.scale + (rest.scale - flowing.scale) * k, flowing.opacity + (rest.opacity - flowing.opacity) * k)
    }

    /// Where dot `index` rests when parked: evenly spaced on the line, full size, a little quieter.
    static func rest(_ index: Int, in box: CGSize = size) -> Pose {
        (CGPoint(x: 2 + (Double(index) + 0.5) / 3 * (box.width - 4), y: box.height / 2), 1, 0.7)
    }

    /// The mark's clock between frames: how far the dots are parked and how far into the flow, which slows as they park.
    @MainActor
    private final class Clock {
        var park: Double?
        var phase = ProcessingMark.flow * 0.3
        var last: Date?

        /// Moves the clock to `date`, toward parked or flowing, and answers the phase and park to draw.
        func step(to date: Date, parked: Bool, still: Bool) -> (ms: Double, park: Double) {
            let target: Double = parked ? 1 : 0
            guard !still, var park else {
                (self.park, last) = (target, nil)
                return (still ? ProcessingMark.flow * 0.3 : phase, target)
            }
            let passed = last.map { date.timeIntervalSince($0) * 1000 } ?? 0, dt = min(64, passed)
            last = date
            let moved = passed / ProcessingMark.park
            park = target > park ? min(target, park + moved) : max(target, park - moved)
            phase += dt * (1 - park)
            self.park = park
            return (phase, park)
        }
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || resting)) { context in
            let now = clock.step(to: context.date, parked: parked, still: reduceMotion || (resting && parked))
            Canvas { canvas, _ in
                canvas.scaleBy(x: scale, y: scale)
                for index in 0..<3 {
                    let pose = Self.pose(index, ms: now.ms, park: now.park)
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
        .task(id: parked) {
            resting = false
            guard parked else { return }
            do { try await Task.sleep(for: .milliseconds(Int(Self.park) + 80)) } catch { return }
            resting = true
        }
    }
}
