import SwiftUI

/// ComposerHost is how both composers (Talk to Dadi's over the page and a thread's at its foot) come out of the dock's bar and
/// go back into it: one mechanism, so they behave alike.
///
/// The composer stays mounted, laid out where it belongs (on the keyboard when it is up, so the keyboard carries it), and is
/// shown only while `open`. Opening, it appears exactly over the bar (offset from its resting frame onto the bar's
/// measured frame, at the bar's width) while the bar's content fades; closing, it goes back onto the bar. The offset and scale run on the
/// keyboard's own curve (`keyboard`), started with the keyboard, so the two motions sum to one and end together: no second
/// motion after the keyboard stops. While it is out the bar keeps its words faint, the slot it left; on the way back it takes
/// the bar's exact height, width and corner, hides its plus and send, and cross-fades with the bar's words just as it reaches
/// the bar, never sliding under the accessory (which the system draws above it). With no bar (landscape), no measured frame or Reduce
/// Motion it is a plain cross-fade.
struct ComposerHost<Content: View>: View {
    /// Whether the composer is wanted.
    let open: Bool
    @ViewBuilder let content: Content

    @Environment(DockStage.self) private var stage: DockStage?
    @ReducedMotion private var reduceMotion
    @State private var shown = false
    /// `open` as of now, which a finishing flight reads (the view value it captured may be stale).
    @State private var wanted = false
    /// True while the composer is drawn over the bar rather than at its own place.
    @State private var atBar = false
    /// Where the composer is laid out now, before its offset.
    @State private var frame: CGRect = .zero
    /// Where it was laid out when it opened, with the keyboard down: where the keyboard brings it back to.
    @State private var rest: CGRect = .zero

    /// The keyboard's own animation curve (UIKit's curve 7 is this spring), which SwiftUI's keyboard avoidance also uses, so
    /// the flight moves in step with the keyboard and stops when it stops.
    static var keyboard: Animation { .interpolatingSpring(mass: 3, stiffness: 1000, damping: 500, initialVelocity: 0) }

    var body: some View {
        let bar = atBar ? toBar(from: rest) : nil
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .environment(\.composerDock, bar?.size.height)
            .frame(width: bar?.size.width)
            .offset(bar?.offset ?? .zero)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(shown)
            .accessibilityHidden(!shown)
            .onChange(of: open, initial: true) { _, now in
                wanted = now
                now ? present() : dismiss()
            }
            .onDisappear { if shown { stage?.covering = false } }
    }

    /// The offset and width that put `place` on the bar (the full bar or, with the tab bar collapsed, the inline one beside
    /// its tab button): laid out at the bar's width rather than scaled, so the words reflow instead of squeezing; nil when
    /// there is nothing to fly from.
    private func toBar(from place: CGRect) -> (offset: CGSize, size: CGSize)? {
        guard !reduceMotion, let bar = stage?.bar, !bar.isEmpty, !place.isEmpty else { return nil }
        return (CGSize(width: bar.midX - place.midX, height: bar.midY - place.midY), bar.size)
    }

    private func present() {
        guard !shown else { return withAnimation(Self.keyboard) { atBar = false } }
        rest = frame
        guard toBar(from: rest) != nil else {
            withAnimation(.easeOut(duration: 0.2)) { shown = true; stage?.covering = true }
            return
        }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { atBar = true; shown = true; stage?.covering = true }
        withAnimation(Self.keyboard) { atBar = false }
    }

    private func dismiss() {
        guard shown else { return }
        guard toBar(from: rest) != nil else {
            withAnimation(.easeOut(duration: 0.2)) { shown = false; stage?.covering = false }
            return
        }
        withAnimation(Self.keyboard) { atBar = true } completion: {
            if !wanted { atBar = false }
        }
        // The system draws the dock's accessory above every app layer, so the composer must be gone before it reaches the bar
        // or it is seen sliding under it: on the keyboard's curve the last bar-height of the way starts about 0.17 s in, and
        // the composer and the bar's own words cross-fade there, in the same place and at the same size.
        Task {
            do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
            guard !wanted else { return }
            withAnimation(.easeInOut(duration: 0.14)) { shown = false; stage?.covering = false }
        }
    }
}

extension EnvironmentValues {
    /// The dock bar's height while a composer is drawn over it (ComposerHost), nil otherwise: the composer then takes the bar's
    /// exact height and corner and hides its plus and send, so the two capsules match pixel for pixel.
    @Entry var composerDock: CGFloat? = nil
}
