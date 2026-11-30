import SwiftUI

/// LaneMark is Thaali's lane mark (LaneChip's `LaneMark`, thaali ff87ae2) at its own 22 by 12 pt size: three sage-deep dots of
/// 3.5 pt. Working is the comet orbit (a turn every 1100 ms, radius 4.25, the tail dots at 70 and 40 percent opacity and 80 and
/// 60 percent scale); thinking is the flow (a pass every 1500 ms). When the motion changes, each dot glides from its pose to the
/// new path over 460 ms on a smoothstep. Under Reduce Motion it holds a still pose at 0.3 of the loop. The figure-eight (working
/// and thinking together) is not ported: no agent state maps to it, since presence has one activity at a time.
struct LaneMark: View {
    /// Whether the agent is thinking (the flow) rather than working through a tool (the comet).
    let thinking: Bool
    @ReducedMotion private var reduceMotion
    /// The poses the dots were in when the motion last changed, and when.
    @State private var glide: (from: [Pose], at: Double)?

    /// The mark's own box and dot, which Agents tiles draw (the thread's flow is `ProcessingMark`).
    static let size = CGSize(width: 22, height: 12)
    static let dot: CGFloat = 3.5

    /// One dot: its centre, scale and opacity.
    typealias Pose = (center: CGPoint, scale: CGFloat, opacity: Double)

    /// Where comet dot `index` is `ms` into the loop.
    static func comet(_ index: Int, ms: Double) -> Pose {
        let a = ms / 1100 * 2 * .pi - Double(index) * 0.75
        return (CGPoint(x: 11 + 4.25 * cos(a), y: 6 + 4.25 * sin(a)), 1 - 0.2 * CGFloat(index), 1 - 0.3 * Double(index))
    }

    /// Where dot `index` is `ms` into the loop of `thinking`'s motion.
    static func pose(_ index: Int, ms: Double, thinking: Bool) -> Pose {
        thinking ? ProcessingMark.pose(index, ms: ms, in: size) : comet(index, ms: ms)
    }

    private func poses(thinking: Bool, now: Double) -> [Pose] {
        let ms = reduceMotion ? (thinking ? 1500 : 1100) * 0.3 : now * 1000
        return (0..<3).map { Self.pose($0, ms: ms, thinking: thinking) }
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let now = context.date.timeIntervalSinceReferenceDate
            let target = poses(thinking: thinking, now: now)
            let k = min(1, max(0, (now - (glide?.at ?? 0)) / 0.46))
            let eased = k * k * (3 - 2 * k)
            Canvas { canvas, _ in
                for index in 0..<3 {
                    var pose = target[index]
                    if let from = glide?.from[index], k < 1 {
                        let t = CGFloat(eased)
                        pose = (CGPoint(x: from.center.x + (pose.center.x - from.center.x) * t, y: from.center.y + (pose.center.y - from.center.y) * t),
                                from.scale + (pose.scale - from.scale) * t, from.opacity + (pose.opacity - from.opacity) * eased)
                    }
                    let r = Self.dot / 2 * pose.scale
                    canvas.fill(Circle().path(in: CGRect(x: pose.center.x - r, y: pose.center.y - r, width: r * 2, height: r * 2)),
                                with: .color(.sageDeep.opacity(pose.opacity)))
                }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onChange(of: thinking) { old, _ in
            guard !reduceMotion else { return }
            let now = Date.now.timeIntervalSinceReferenceDate
            glide = (poses(thinking: old, now: now), now)
        }
        .accessibilityHidden(true)
    }
}
