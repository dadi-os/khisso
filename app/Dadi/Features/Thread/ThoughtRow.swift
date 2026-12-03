import SwiftUI

/// ThoughtRow is one thought inside a work block's open body, in order between the calls around it, never at the thread's
/// root or folded into a group: a quiet italic passage on a sage rule, its surrounding blank lines trimmed, cut to three lines
/// with Read more, which opens it where it stands (Show less closes it). `quiet` draws an arrival's excerpt the same way in
/// plain faint text on a plain rule, so it never reads as the agent's own thinking.
struct ThoughtRow: View {
    let text: String
    /// An arrival's excerpt: plain faint text on the plain rule, not an italic thought.
    var quiet = false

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
        .overlay(alignment: .leading) { Capsule().fill(quiet ? Color.rule : Color.sageLine).frame(width: 2) }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(quiet ? "Message" : "Thought")
    }

    /// A thought without the blank lines models leave around it, which would draw as an empty line under it.
    static func tidy(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var passage: some View {
        Text(Self.tidy(text))
            .font(.footnote)
            .italic(!quiet)
            .foregroundStyle(quiet ? Color.inkFaint : Color.inkMuted)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
