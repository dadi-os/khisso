import SwiftUI

/// A conversation's unread count: a capsule of sage-tinted Liquid Glass (a fixed tint, so the white count stays legible in light and dark; glass, because a flat
/// badge on a tile is washed out by the grid's glass layer).
struct UnreadBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, Spacing.x2)
            .frame(minWidth: 22, minHeight: 22)
            .glassEffect(.regular.tint(Color.sageFill.opacity(0.95)), in: .capsule)
            .transition(.scale.combined(with: .opacity))
            .accessibilityLabel("\(count) unread")
    }
}
