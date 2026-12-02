import SwiftUI

/// LiveThinking is the thinking of a running wake's step in flight, at the wake's end: all of it seen so far (ThoughtStitcher),
/// append-only, growing in place under a sage dot. A long thought scrolls inside a cap of about 40% of the phone's height,
/// kept at its newest text while the reader is at its end (scrolled up, it stays where they are). It is not announced at
/// every word: VoiceOver reads it when asked. When the step is written as a turn it closes (its height easing away, at once
/// under Reduce Motion) and the turn's "Thought for 12s" row and its tool calls take its place. Nothing when there is none.
struct LiveThinking: View {
    let thought: HeldThought?

    /// The most the block takes before it scrolls: about 40% of an iPhone's height.
    private static let cap: CGFloat = 360
    /// How far from its end, in points, the block still counts as followed.
    private static let follow: CGFloat = 24

    @ReducedMotion private var reduced
    @State private var textHeight: CGFloat = 0
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var following = true

    var body: some View {
        Group {
            if let thought {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    HStack(spacing: Spacing.x1) {
                        Circle().fill(Color.sage).frame(width: 6, height: 6)
                        Text("Thinking").font(.caption.weight(.semibold)).foregroundStyle(.sageText)
                    }
                    ScrollView {
                        Text(thought.text)
                            .font(.caption)
                            .italic()
                            .foregroundStyle(.inkMuted)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
                    }
                    .scrollPosition($position)
                    .scrollBounceBehavior(.basedOnSize)
                    .onScrollGeometryChange(for: Bool.self) { geometry in
                        geometry.contentSize.height - geometry.contentOffset.y - geometry.containerSize.height <= Self.follow
                    } action: { _, atEnd in
                        following = atEnd
                    }
                    .frame(height: min(max(textHeight, 1), Self.cap))
                    .onChange(of: thought.text) {
                        if following { position.scrollTo(edge: .bottom) }
                    }
                }
                .padding(.leading, Spacing.x3)
                .overlay(alignment: .leading) { Rectangle().fill(Color.sageLine).frame(width: 1) }
                .clipped()
                .transition(.opacity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Thinking now")
                .accessibilityValue(thought.text)
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(reduced ? nil : .easeOut(duration: 0.2), value: thought == nil)
        .animation(reduced ? nil : .easeOut(duration: 0.2), value: min(textHeight, Self.cap))
    }
}
