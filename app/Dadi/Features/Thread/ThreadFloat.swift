import SwiftUI

/// ThreadFloat is what floats just above a thread's composer: the activity chip and the scroll-to-newest button, centred. It
/// is an overlay on the messages, not part of the bottom bar, so it appearing or leaving never changes the bar's height or
/// the list's insets (inserting it into the bar made the thread re-lay-out and jump as you reached the end). Sitting in the
/// bar's safe area, it follows the composer as it grows and rides the keyboard. The button grows out of the chip's glass when
/// the chip shows, and out of nothing when it does not. Only the chip and the button take up space or touches.
struct ThreadFloat: View {
    /// What Hath says the agent is doing, for the chip.
    let state: AgentState
    /// True while the newest message is off screen and the search is closed, which brings the button.
    let showsNewest: Bool
    /// Scrolls to the newest message.
    let toNewest: () -> Void

    @Namespace private var glass
    /// The button's diameter: the chip's height, so the two stay level at every text size.
    @ScaledMetric(relativeTo: .subheadline) private var side = ActivityChip.height

    var body: some View {
        GlassEffectContainer(spacing: Spacing.x2) {
            HStack(spacing: Spacing.x2) {
                if ActivityChip.label(state) != nil { ActivityChip(glass: glass, state: state) }
                if showsNewest {
                    newest
                        .glassEffectID("newest", in: glass)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
        }
        .padding(.bottom, Spacing.x2)
        .animation(Motion.settle, value: ActivityChip.label(state))
        .animation(Motion.snap, value: showsNewest)
    }

    /// The glass circle that returns to the newest message.
    private var newest: some View {
        Button(action: toNewest) {
            Image(systemName: "chevron.down")
                .font(.body.weight(.semibold))
                .foregroundStyle(.sageText)
                .frame(width: side, height: side)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .frostedBacking(.circle)
        .glassEffect(.regular.tint(Color.bone.opacity(0.6)).interactive(), in: .circle)
        .accessibilityLabel("Scroll to newest message")
    }
}
