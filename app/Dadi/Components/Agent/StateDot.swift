import SwiftUI

/// An agent's state as a dot: sage and pulsing while it works, tide while it waits (filled in a header, a ring in
/// a list), grey at rest. A late-ink ring says its answer is overdue or its job stopped; in a header a stopped job takes
/// the whole dot.
struct StateDot: View {
    let state: AgentState
    /// Whether the job's answer time passed with nothing sent.
    var overdue = false
    /// The header's orb: bigger, waiting is filled and a stopped job fills it late-ink.
    var header = false

    @ReducedMotion private var reduceMotion

    private var size: CGFloat { header ? 12 : 9 }

    var body: some View {
        ZStack {
            if state == .working && !reduceMotion {
                Circle()
                    .fill(Color.sage.opacity(0.5))
                    .frame(width: size, height: size)
                    .phaseAnimator([false, true]) { halo, out in
                        halo.scaleEffect(out ? 2.2 : 1).opacity(out ? 0 : 0.6)
                    } animation: { out in out ? .easeOut(duration: 2.4) : nil }
            }
            dot
            if (overdue || state == .stopped) && !(header && state == .stopped) {
                Circle().strokeBorder(Color.lateInk, lineWidth: 1.5).frame(width: size + 6, height: size + 6)
            }
        }
        .frame(width: size + 6, height: size + 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.words(overdue: overdue))
    }

    @ViewBuilder
    private var dot: some View {
        switch state {
        case .stopped where header: Circle().fill(Color.lateInk).frame(width: size, height: size)
        case .working: Circle().fill(Color.sage).frame(width: size, height: size)
        case .waiting where header: Circle().fill(Color.tide).frame(width: size, height: size)
        case .waiting: Circle().strokeBorder(Color.tide, lineWidth: 1.5).frame(width: size, height: size)
        case .idle, .stopped: Circle().fill(Color.inkFaint.opacity(0.55)).frame(width: size, height: size)
        }
    }
}
