import SwiftUI

/// GlassPebble is a round glass control holding a symbol, tinted by what it stands for, with an optional ring around it. A
/// lit lamp is a pebble in its own light whose ring is its brightness; Control Center draws its tiles the same way. Custom
/// because Apple has no round tinted control with a progress ring; the glass, symbols and animation are the system's.
struct GlassPebble: View {
    let symbol: String
    /// The glass tint, and the ring's colour unless the ring carries its own.
    var hue: Color = .sageDeep
    /// The symbol's colour.
    var ink: Color = .secondary
    var size: CGFloat = 84
    /// How strongly the glass is tinted, 0 to 1.
    var strength: Double = 0.16
    var ring: PebbleRing = .none

    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .fontWeight(.semibold)
            .scaledToFit()
            .frame(width: size * 0.38, height: size * 0.38)
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .glassEffect(.dadiHued(hue, strength: strength), in: .circle)
            .overlay { ringView }
            .contentTransition(.symbolEffect(.replace))
            .dadiAnimation(Motion.settle, value: ring)
    }

    @ViewBuilder private var ringView: some View {
        switch ring {
        case .none:
            EmptyView()
        case .progress(let fraction, let color):
            ZStack {
                Circle().stroke(color.opacity(0.16), lineWidth: 3)
                Circle().trim(from: 0, to: max(0.02, fraction)).stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            .padding(-Spacing.x1)
        case .dashed(let color):
            Circle().strokeBorder(color.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [3, 4])).padding(-Spacing.x1)
        }
    }
}
