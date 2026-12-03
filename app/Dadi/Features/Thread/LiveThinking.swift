import SwiftUI

/// LiveThinking is the thinking of the agent's model call in flight, at the end of the open live pill: all of it seen so far
/// (ThoughtStitcher), append-only, growing in place under a sage dot, and the pill's body follows its newest words unless the
/// reader scrolled up. It is not announced at every word: VoiceOver reads it when asked. When the step is written as a turn it closes (at once under Reduce Motion) and
/// the turn's thought and its tool calls take its place. Nothing when there is none.
struct LiveThinking: View {
    let thought: HeldThought?

    @ReducedMotion private var reduced

    var body: some View {
        Group {
            if let thought {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    HStack(spacing: Spacing.x1) {
                        Circle().fill(Color.sage).frame(width: 6, height: 6)
                        Text("Thinking").font(.caption.weight(.semibold)).foregroundStyle(.sageText)
                    }
                    Text(ThoughtRow.tidy(thought.text))
                        .font(.caption)
                        .italic()
                        .foregroundStyle(.inkMuted)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Thinking now")
                .accessibilityValue(ThoughtRow.tidy(thought.text))
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(reduced ? nil : .easeOut(duration: 0.2), value: thought == nil)
    }
}
