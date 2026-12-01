import SwiftUI

/// ThreadFloat is what floats just above a thread's composer or dock: the activity chip and the scroll-to-newest button, side by
/// side in one centred row so they can never overlap, at one shared height. It is the thread's bottom safe-area inset above the
/// composer or dock (not part of that bar), so the messages' scroll insets include it: at rest no message sits under the chip,
/// and scrolling to the newest lands the last message above it, at the chip's real Dynamic Type height. The button is a plain
/// 44 pt glass circle with a chevron that scales and fades in and out; no shared glass with the chip (that morph drew the
/// chip's word and the chevron over each other). Only the chip and the button take touches.
struct ThreadFloat: View {
    /// What Hath says the agent is doing, for the chip.
    let state: AgentState
    /// True while the newest message is more than a screen away and the search is closed, which brings the button.
    let showsNewest: Bool
    /// Scrolls to the newest message.
    let toNewest: () -> Void

    /// The button's diameter: the chip's height, so the two stay level at every text size.
    @ScaledMetric(relativeTo: .subheadline) private var side = ActivityChip.height

    var body: some View {
        HStack(spacing: Spacing.x2) {
            if ActivityChip.label(state) != nil { ActivityChip(state: state) }
            if showsNewest {
                newest.transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.bottom, ActivityChip.label(state) != nil || showsNewest ? Spacing.x2 : 0)
        .animation(Motion.settle, value: ActivityChip.label(state))
        .animation(.smooth(duration: 0.25), value: showsNewest)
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
