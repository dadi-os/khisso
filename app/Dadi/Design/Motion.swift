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
    /// The pinned agents reflowing: rows entering, leaving and gliding to their new places.
    static let reflow = Animation.spring(response: 0.6, dampingFraction: 0.8)
    /// A check drawing in (thaali's 0.32 s).
    static let draw = Animation.easeOut(duration: 0.32)
    /// A quick change that should not be noticed as motion.
    static let fast = Animation.easeOut(duration: 0.18)
    /// A ticked row leaving its group.
    static let exit = Animation.smooth(duration: 0.32)
    /// The status pill growing open or shut (Thaali's WorkPill: width and corners over 280 ms).
    static let grow = Animation.smooth(duration: 0.28)
    /// A message arriving in a thread: thaali's ease, a quarter of a second.
    static let arrive = eased(0.24)

    /// Thaali's one ease (`--ease`, cubic-bezier(0.22, 0.61, 0.36, 1)) over `seconds`: the status pill's steps.
    static func eased(_ seconds: Double) -> Animation { .timingCurve(0.22, 0.61, 0.36, 1, duration: seconds) }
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
        content.animation(reduced && animation != nil ? Motion.fast : animation, value: value)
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
    /// `.animation(_:value:)` that crossfades quickly under Reduce Motion: no movement, but changes still arrive as a transition.
    func dadiAnimation<Value: Equatable>(_ animation: Animation? = Motion.settle, value: Value) -> some View {
        modifier(DadiAnimation(animation: animation, value: value))
    }

    /// Plays an ambient loop: sets `flag` under `animation` while `active`, and leaves it false when Reduce Motion is on.
    func ambient(_ animation: Animation, _ flag: Binding<Bool>, while active: Bool = true) -> some View {
        modifier(Ambient(animation: animation, flag: flag, active: active))
    }
}

/// A transition that fades and, unless Reduce Motion is on, also drifts: in from an `edge` by its own size, scaled from `scale`
/// about `anchor`, and shifted by `offset`. Under Reduce Motion it is the fade alone, so no movement transition is written raw.
struct Drift: Transition {
    var edge: Edge?
    var scale: CGFloat = 1
    var anchor: UnitPoint = .center
    var offset: CGFloat = 0

    func body(content: Content, phase: TransitionPhase) -> some View {
        DriftBody(content: content, away: !phase.isIdentity, drift: self)
    }
}

private struct DriftBody<Content: View>: View {
    let content: Content
    let away: Bool
    let drift: Drift
    @ReducedMotion private var reduced

    var body: some View {
        let moves = away && !reduced
        content
            .opacity(away ? 0 : 1)
            .scaleEffect(moves ? drift.scale : 1, anchor: drift.anchor)
            .offset(y: moves ? drift.offset : 0)
            .visualEffect { view, proxy in
                let edge = moves ? drift.edge : nil
                let x = edge == .trailing ? proxy.size.width : edge == .leading ? -proxy.size.width : 0
                let y = edge == .bottom ? proxy.size.height : edge == .top ? -proxy.size.height : 0
                return view.offset(x: x, y: y)
            }
    }
}

extension Transition where Self == Drift {
    /// Fade plus drift, which is the fade alone under Reduce Motion.
    static func drift(edge: Edge? = nil, scale: CGFloat = 1, anchor: UnitPoint = .center, offset: CGFloat = 0) -> Drift {
        Drift(edge: edge, scale: scale, anchor: anchor, offset: offset)
    }
}
