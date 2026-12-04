import SwiftUI

/// The ground every dadi screen sits on, as Thaali draws it (`FieldBloom.tsx`, `tokens.css`, Thaali 78e7db5): a flat bone
/// ground (a dark base in dark mode) with nine faint pools of sage, cool and warm light, each a radial gradient from its
/// peak to nothing at its edge. Each pool drifts a few percent of its own size and breathes a few percent in scale, on
/// its own 23 to 43 second cycle from its own starting point, so they never move together. The drift is keyframe
/// animation of the pools' transforms only, run by the render loop; Reduce Motion holds them still.
struct FieldBloom: View {
    /// One pool: its centre in fractions of the ground's width and height, its diameter as a fraction of the width, its
    /// hue and peak strength, and its drift's length and starting point in seconds.
    struct Pool {
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let hue: Hue
        let strength: Double
        let drift: Double
        let phase: Double
    }

    /// A pool's colour family.
    enum Hue {
        case sage, cool, warm
    }

    /// Thaali's nine pools, in its order.
    static let pools: [Pool] = [
        Pool(x: 0.08, y: 0.10, size: 0.53, hue: .sage, strength: 0.28, drift: 31, phase: -4),
        Pool(x: 0.92, y: 0.08, size: 0.46, hue: .cool, strength: 0.25, drift: 37, phase: -19),
        Pool(x: 0.50, y: 0.52, size: 0.51, hue: .warm, strength: 0.21, drift: 41, phase: -11),
        Pool(x: 0.12, y: 0.88, size: 0.48, hue: .sage, strength: 0.24, drift: 29, phase: -23),
        Pool(x: 0.78, y: 0.72, size: 0.44, hue: .cool, strength: 0.19, drift: 34, phase: -8),
        Pool(x: 0.90, y: 0.40, size: 0.34, hue: .warm, strength: 0.18, drift: 23, phase: -15),
        Pool(x: 0.36, y: 0.20, size: 0.32, hue: .sage, strength: 0.18, drift: 27, phase: -2),
        Pool(x: 0.24, y: 0.56, size: 0.39, hue: .cool, strength: 0.15, drift: 43, phase: -30),
        Pool(x: 0.64, y: 0.94, size: 0.37, hue: .warm, strength: 0.18, drift: 25, phase: -17),
    ]

    /// Where a pool is in its drift: offsets in fractions of its own side, and its scale.
    struct Drift {
        var x: CGFloat
        var y: CGFloat
        var scale: CGFloat
    }

    /// Thaali's `field-drift` keyframes: at rest, then 5 percent right and 4 up at 1.07, then 4 left and 3 down at 0.96.
    static let keys = [Drift(x: 0, y: 0, scale: 1), Drift(x: 0.05, y: -0.04, scale: 1.07), Drift(x: -0.04, y: 0.03, scale: 0.96)]

    /// One whole cycle of a pool's drift (forward through the keyframes, then back, as CSS's `alternate`) as legs, each
    /// half the pool's drift long, rotated to start at the leg its phase puts it in; and the keyframe that leg starts from.
    static func cycle(_ pool: Pool) -> (from: Drift, legs: [Drift]) {
        let legs = [keys[1], keys[2], keys[1], keys[0]]
        let into = (-pool.phase).truncatingRemainder(dividingBy: 2 * pool.drift)
        let start = Int(into / (pool.drift / 2)) % legs.count
        return (legs[(start + legs.count - 1) % legs.count], Array(legs[start...] + legs[..<start]))
    }

    @ReducedMotion private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                ForEach(Self.pools.indices, id: \.self) { index in
                    pool(Self.pools[index], in: size)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .background(ground)
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// One pool, drifting through its legs on the render loop (each leg eased in and out over half its drift), or
    /// still at rest under Reduce Motion.
    @ViewBuilder private func pool(_ pool: Pool, in size: CGSize) -> some View {
        let side = pool.size * size.width
        let circle = Circle()
            .fill(RadialGradient(colors: [color(pool.hue).opacity(pool.strength * gain), color(pool.hue).opacity(0)], center: .center, startRadius: 0, endRadius: side / 2))
            .frame(width: side, height: side)
        let origin = CGPoint(x: pool.x * size.width - side / 2, y: pool.y * size.height - side / 2)
        if reduceMotion {
            circle.offset(x: origin.x, y: origin.y)
        } else {
            let cycle = Self.cycle(pool)
            circle.keyframeAnimator(initialValue: cycle.from, repeating: true) { content, drift in
                content.scaleEffect(drift.scale).offset(x: origin.x + drift.x * side, y: origin.y + drift.y * side)
            } keyframes: { _ in
                KeyframeTrack(\.x) { for leg in cycle.legs { LinearKeyframe(leg.x, duration: pool.drift / 2, timingCurve: .easeInOut) } }
                KeyframeTrack(\.y) { for leg in cycle.legs { LinearKeyframe(leg.y, duration: pool.drift / 2, timingCurve: .easeInOut) } }
                KeyframeTrack(\.scale) { for leg in cycle.legs { LinearKeyframe(leg.scale, duration: pool.drift / 2, timingCurve: .easeInOut) } }
            }
        }
    }

    /// Dark mode draws the same pools at 0.48 of their strength, so each sets off the dark base by as much as it sets off
    /// bone in light (their mean CIELAB difference from the ground, about 7, the same in both); a pool lifts a dark ground
    /// far more visibly than it tints a light one.
    private var gain: Double { scheme == .dark ? 0.48 : 1 }

    private func color(_ hue: Hue) -> Color {
        switch (hue, scheme == .dark) {
        case (.sage, false): Color(red: 0x8f / 255, green: 0xbe / 255, blue: 0x86 / 255)
        case (.cool, false): Color(red: 0x8c / 255, green: 0xc0 / 255, blue: 0xd8 / 255)
        case (.warm, false): Color(red: 0xea / 255, green: 0xcb / 255, blue: 0x9b / 255)
        case (.sage, true): Color(red: 0x8f / 255, green: 0xae / 255, blue: 0x7e / 255)
        case (.cool, true): Color(red: 0x6f / 255, green: 0x9d / 255, blue: 0xb3 / 255)
        case (.warm, true): Color(red: 0xb7 / 255, green: 0x9a / 255, blue: 0x6a / 255)
        }
    }

    /// The flat ground under the pools: bone, or the dark base.
    private var ground: LinearGradient {
        scheme == .dark
            ? LinearGradient(colors: [Color(red: 0x16 / 255, green: 0x18 / 255, blue: 0x14 / 255), Color(red: 0x12 / 255, green: 0x14 / 255, blue: 0x10 / 255)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(red: 0xfa / 255, green: 0xfa / 255, blue: 0xf7 / 255), Color(red: 0xf7 / 255, green: 0xf9 / 255, blue: 0xf4 / 255)], startPoint: .top, endPoint: .bottom)
    }
}

extension View {
    /// Puts the field behind a page in a navigation stack, under its bars and its list (whose own grouped ground is
    /// hidden so the field shows between the rows' cards).
    func fieldGround() -> some View {
        scrollContentBackground(.hidden)
            .containerBackground(for: .navigation) { FieldBloom() }
    }
}
