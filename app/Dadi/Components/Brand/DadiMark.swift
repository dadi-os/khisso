import SwiftUI

/// DadiMark is the Talk to Dadi mark: the Gujarati da in a ring, with a sage arc turning round it while Dadi routes. It is
/// the dock bar's, the landscape bar button's and the thread bar's routing mark. The arc stops under Reduce Motion.
struct DadiMark: View {
    var size: CGFloat = 26
    /// True while a router run is in flight: the arc turns.
    var active = false
    var tint: Color = .sageDeep
    @State private var turn = false

    var body: some View {
        ZStack {
            Circle().strokeBorder(tint.opacity(0.45), lineWidth: max(1.2, size * 0.06))
            if active {
                Circle().trim(from: 0, to: 0.28)
                    .stroke(tint, style: StrokeStyle(lineWidth: max(1.6, size * 0.08), lineCap: .round))
                    .padding(size * 0.03)
                    .rotationEffect(.degrees(turn ? 360 : 0))
            }
            Text("દ").font(.wordmark(size * 0.55, weight: .semibold))
                .inkCentered(.letter, size: size * 0.55)
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .ambient(.linear(duration: 1.3).repeatForever(autoreverses: false), $turn, while: active)
        .accessibilityHidden(true)
    }
}
