import SwiftUI

/// dadi's motion, matching thaali's timings: springs for anything a finger
/// moves, the slow ease for content, and the breath for ambient pulses.
enum Motion {
    /// Content settling into place (thaali's 550 ms ease).
    static let settle = Animation.smooth(duration: 0.55)
    /// Controls and sheets.
    static let snap = Animation.snappy(duration: 0.32)
    /// A small celebratory bounce, for success only.
    static let pop = Animation.bouncy(duration: 0.5, extraBounce: 0.12)
    /// The ambient breath, 2.4 s each way.
    static let breath = Animation.easeInOut(duration: 2.4).repeatForever(autoreverses: true)
    /// A check drawing in (thaali's 0.32 s).
    static let draw = Animation.easeOut(duration: 0.32)
    /// A quick change that should not be noticed as motion.
    static let fast = Animation.easeOut(duration: 0.18)
    /// A ticked row leaving its group.
    static let exit = Animation.smooth(duration: 0.32)
    /// How long a ticked row waits before it changes group, so the tick is seen first.
    static let exitDelay: Duration = .milliseconds(380)
}
