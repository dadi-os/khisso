import SwiftUI

/// StandingBadge marks what an agent's newest message leaves open, apart from its run state: a speech bubble in tide when it
/// needs Ankur's input, a raised hand in the late tone when it is blocked. It sits on the tile's other shoulder from the
/// state's mark because a standing is independent of the state.
struct StandingBadge: View {
    let kind: Standing.Kind
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: kind == .needsInput ? "ellipsis.bubble.fill" : "hand.raised.fill").resizable().scaledToFit()
            .frame(width: size * 0.55, height: size * 0.55)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .glassEffect(.regular.tint((kind == .needsInput ? Color.tide : Color.lateInk).opacity(0.95)), in: .circle)
            .accessibilityHidden(true)
    }
}

extension Standing.Kind {
    /// The standing in words, as the tile's line and VoiceOver say it.
    var words: String { self == .needsInput ? "Needs your input" : "Blocked" }
}
