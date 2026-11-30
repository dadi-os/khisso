import SwiftUI

/// ComposerHost is how both composers (Talk to Dadi's over the page and a thread's at its foot) come out of the dock's bar and
/// go back into it: one mechanism, so they behave alike.
///
/// The composer stays mounted, laid out where it belongs (on the keyboard when it is up, so it rides the keyboard by layout,
/// with the keyboard's own timing), and is shown only while `open`. Opening, it appears exactly on the bar (an offset from its
/// resting place to the bar's measured frame) while the bar's content fades, and one spring takes the offset to nothing as the
/// keyboard lifts it. Closing reverses it: the keyboard lowers it and the spring carries it back onto the bar; when it lands,
/// the bar's content returns and the composer hides. With no bar (landscape), no measured frame or Reduce Motion it is a plain
/// cross-fade.
struct ComposerHost<Content: View>: View {
    /// Whether the composer is wanted.
    let open: Bool
    @ViewBuilder let content: Content

    @Environment(DockStage.self) private var stage: DockStage?
    @ReducedMotion private var reduceMotion
    @State private var shown = false
    /// `open` as of now, which a finishing flight reads (the view value it captured may be stale).
    @State private var wanted = false
    @State private var offset: CGSize = .zero
    /// Where the composer is laid out now, before its offset.
    @State private var frame: CGRect = .zero
    /// Where it was laid out when it opened, with the keyboard down: where the keyboard brings it back to.
    @State private var rest: CGRect = .zero

    /// The flight between the bar and the composer.
    private static var flight: Animation { .spring(response: 0.42, dampingFraction: 0.9) }

    var body: some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .offset(offset)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(shown)
            .accessibilityHidden(!shown)
            .onChange(of: open, initial: true) { _, now in
                wanted = now
                now ? present() : dismiss()
            }
            .onDisappear { if shown { stage?.covering = false } }
    }

    /// The offset from `place` onto the bar; nil when there is nothing to fly from.
    private func toBar(from place: CGRect) -> CGSize? {
        guard !reduceMotion, let bar = stage?.bar, !bar.isEmpty, !place.isEmpty else { return nil }
        return CGSize(width: bar.midX - place.midX, height: bar.midY - place.midY)
    }

    private func present() {
        guard !shown else { return withAnimation(Self.flight) { offset = .zero } }
        rest = frame
        guard let start = toBar(from: rest) else {
            withAnimation(.easeOut(duration: 0.2)) { shown = true; stage?.covering = true }
            return
        }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { offset = start; shown = true; stage?.covering = true }
        withAnimation(Self.flight) { offset = .zero }
    }

    private func dismiss() {
        guard shown else { return }
        guard let end = toBar(from: rest) else {
            withAnimation(.easeOut(duration: 0.2)) { shown = false; stage?.covering = false }
            return
        }
        withAnimation(Self.flight) { offset = end } completion: {
            guard !wanted else { return }
            withAnimation(.easeOut(duration: 0.15)) { shown = false; stage?.covering = false } completion: {
                if !wanted { offset = .zero }
            }
        }
    }
}
