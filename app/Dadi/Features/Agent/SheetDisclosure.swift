import SwiftUI

/// SheetDisclosure is the agent sheet's one disclosure (a wake, a routine, the charter, a tool call, a thought): a full-width
/// plain button row, its label beside a chevron that turns, over content that is built only while it is open. Opening grows
/// the row under a clip, so the content is uncovered as the rows below move down rather than faded in over them; under Reduce
/// Motion it opens at once. Its owner holds whether it is open, so every row opens and closes on its own.
struct SheetDisclosure<Label: View, Content: View>: View {
    /// Whether the content shows.
    let open: Bool
    /// Opens or closes the row; called inside the opening animation.
    let toggle: () -> Void
    /// A smaller row, for a tool call or a thought inside an open wake.
    var compact = false
    /// The row's UI-test identifier ("wake-row").
    var identifier = ""
    @ViewBuilder let label: () -> Label
    @ViewBuilder let content: () -> Content

    @ReducedMotion private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if reduced { toggle() } else { withAnimation(Motion.snap) { toggle() } }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                    label().frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(compact ? .caption2.weight(.semibold) : .footnote.weight(.semibold))
                        .foregroundStyle(.inkFaint)
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, compact ? Spacing.x1 : Spacing.x2)
                .frame(minHeight: compact ? 32 : 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(identifier)
            if open {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, compact ? Spacing.x2 : Spacing.x3)
                    .transition(.identity)
            }
        }
        .clipped()
    }
}
