import SwiftUI

/// dadi's motion, matching thaali's timings: springs for anything a finger
/// moves, the slow ease for content, and the breath for ambient pulses.
enum Motion {
    /// Content settling into place (thaali's 550 ms ease).
    static let settle = Animation.smooth(duration: 0.55)
    /// The system keyboard's own spring (critically damped; read from the animation the system puts on a view tied to
    /// `keyboardLayoutGuide`, iOS 27), for what changes shape while the keyboard carries it.
    static let keyboard = Animation.interpolatingSpring(mass: 1, stiffness: 555.0265, damping: 47.118)
    /// Controls and sheets.
    static let snap = Animation.snappy(duration: 0.32)
    /// A small celebratory bounce, for success only.
    static let pop = Animation.bouncy(duration: 0.5, extraBounce: 0.12)
    /// The ambient breath, 2.4 s each way.
    static let breath = Animation.easeInOut(duration: 2.4).repeatForever(autoreverses: true)
    /// The Now grid reflowing: tiles entering, leaving and gliding to their new places.
    static let reflow = Animation.spring(response: 0.6, dampingFraction: 0.8)
    /// A check drawing in (thaali's 0.32 s).
    static let draw = Animation.easeOut(duration: 0.32)
    /// A quick change that should not be noticed as motion.
    static let fast = Animation.easeOut(duration: 0.18)
    /// A ticked row leaving its group.
    static let exit = Animation.smooth(duration: 0.32)
    /// The status pill growing open or shut (Thaali's WorkPill: width and corners over 280 ms).
    static let grow = Animation.smooth(duration: 0.28)
    /// The live status pill leaving the composer and landing in the thread as its block (Thaali's 420 ms flight).
    static let flight = Animation.smooth(duration: 0.42)
    /// How long a ticked row waits before it changes group, so the tick is seen first.
    static let exitDelay: Duration = .milliseconds(380)
}

/// Whether Reduce Motion is on: the one reading of the setting, so no view reads the environment key itself.
@propertyWrapper
struct ReducedMotion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.holdsStill) private var held

    var wrappedValue: Bool { reduced || held }
}

private struct HoldsStillKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True when a view tree is held as if Reduce Motion were on: the system setting is read-only, so the harness sets this to
    /// photograph the still poses.
    var holdsStill: Bool {
        get { self[HoldsStillKey.self] }
        set { self[HoldsStillKey.self] = newValue }
    }
}

private struct DadiAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation?
    let value: Value
    @ReducedMotion private var reduced

    func body(content: Content) -> some View {
        content.animation(reduced ? nil : animation, value: value)
    }
}

private struct Ambient: ViewModifier {
    let animation: Animation
    @Binding var flag: Bool
    let active: Bool
    @ReducedMotion private var reduced

    func body(content: Content) -> some View {
        content.onChange(of: active, initial: true) {
            flag = false
            guard active, !reduced else { return }
            withAnimation(animation) { flag = true }
        }
    }
}

extension View {
    /// `.animation(_:value:)` that stands still under Reduce Motion.
    func dadiAnimation<Value: Equatable>(_ animation: Animation? = Motion.settle, value: Value) -> some View {
        modifier(DadiAnimation(animation: animation, value: value))
    }

    /// Plays an ambient loop: sets `flag` under `animation` while `active`, and leaves it false when Reduce Motion is on.
    func ambient(_ animation: Animation, _ flag: Binding<Bool>, while active: Bool = true) -> some View {
        modifier(Ambient(animation: animation, flag: flag, active: active))
    }
}
