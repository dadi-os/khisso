import SwiftUI

/// ThoughtRow is one thought of a finished work block at the thread's root, on the messages' leading edge rather than in a
/// folder: a quiet italic passage on a sage rule, cut to three lines with Read more, which opens it where it stands (Show less
/// closes it). A block's thoughts sit in time order above its pill, which holds the calls and what reached the agent.
struct ThoughtRow: View {
    let text: String

    @ReducedMotion private var reduced
    @State private var open = false
    /// The passage's height in full and cut to three lines, measured, so Read more shows only when it cuts something.
    @State private var full: CGFloat = 0
    @State private var cut: CGFloat = 0

    /// The lines a thought shows before Read more.
    static let lines = 3

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            passage
                .lineLimit(open ? nil : Self.lines)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !open { cut = $0 } }
                .background {
                    passage.fixedSize(horizontal: false, vertical: true).hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { full = $0 }
                }
            if full > cut + 1 || open {
                Button(open ? "Show less" : "Read more") {
                    if reduced { open.toggle() } else { withAnimation(Motion.snap) { open.toggle() } }
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.sageDeep)
                .frame(minHeight: 32)
                .contentShape(.rect)
            }
        }
        .padding(.leading, Spacing.x3)
        .overlay(alignment: .leading) { Capsule().fill(Color.sageLine).frame(width: 2) }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Thought")
    }

    private var passage: some View {
        Text(text)
            .font(.footnote)
            .italic()
            .foregroundStyle(.inkMuted)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
