import SwiftUI

/// UnreadBubble is an agent's unread count in a sage bubble on a row's right edge: 1 to 99, then 99+. It grows with Dynamic Type
/// and is hidden from VoiceOver; the row's label says the count.
struct UnreadBubble: View {
    /// How many replies are unread.
    let count: Int

    /// The bubble's words: the count up to 99, then "99+".
    nonisolated static func label(_ count: Int) -> String { count > 99 ? "99+" : String(count) }

    @ScaledMetric(relativeTo: .caption) private var side: CGFloat = 20

    var body: some View {
        Text(Self.label(count))
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(Color.bone)
            .padding(.horizontal, Spacing.x2)
            .frame(minWidth: side, minHeight: side)
            .background(Color.sageDeep, in: .capsule)
            .accessibilityHidden(true)
    }
}
