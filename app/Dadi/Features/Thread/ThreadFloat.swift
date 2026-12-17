import SwiftUI

/// ThreadFloat is what floats just above a thread's composer or dock: the live status pill and the scroll-to-newest button,
/// side by side in one centred row so they can never overlap, at one shared height. It is an overlay on the messages, not part
/// of the bottom bar, so it appearing or leaving never changes the bar's height or the list's insets. The button is a plain
/// 44 pt glass circle with a chevron that scales and fades in and out. Only the pill and the button take touches.
///
/// The live pill (StatusPill) is one pill for working and waiting: it says `working` with the three dots flowing while the
/// agent works (or while the thread still holds its running block) and `waiting` with the dots parked while it watches,
/// the dots gliding between the two and the word fading in place; nothing at rest. What woke the block it carries is one
/// faint line directly above it, the same line that sits above the block in the thread (WorkWake). A tap grows it up over
/// the thread, its face staying where it was: a pinned top that says what Hath says the agent is doing now, what it waits
/// on and for how long (LiveStatus), and under it, scrolling, everything the agent thought and did in the block the pill
/// carries, live, following its newest line unless the reader scrolled up. It opens before any block exists, onto the top
/// alone. A waiting agent keeps the block it ended with in the pill. When the agent rests, or something newer follows the
/// block, the pill is gone and the block is in the thread in the same frame, still saying the pill's word, which it
/// rewrites into its own line (WorkBlockRow): never two pills. A pill that carried nothing fades.
struct ThreadFloat: View {
    let agentId: String
    /// What Hath says the agent is doing.
    let presence: Presence
    /// The block the pill carries (ThreadHistory.carried).
    let carried: WorkBlock?
    /// What woke that block, when Ankur's message did not.
    let wake: WorkWake?
    /// The pill is open.
    @Binding var open: Bool
    /// True while the pill carries a block that will land in the thread when it goes: it then goes at once, without a fade.
    let lands: Bool
    /// True once Ankur has scrolled the thread and while the search is closed: the button then shows while the newest message
    /// is more than a screen away (`room`).
    let newestArmed: Bool
    /// The thread's scroll geometry, which only the float reads.
    let room: ThreadRoom
    /// Scrolls to the newest message.
    let toNewest: () -> Void

    @Environment(AgentsStore.self) private var agents
    @ReducedMotion private var reduced
    @ScaledMetric(relativeTo: .footnote) private var side = StatusPillKind.height
    /// The open pill's body, measured, so it is as tall as what it holds up to its limit.
    @State private var bodyHeight: CGFloat = 0

    private var showsNewest: Bool { newestArmed && room.farFromBottom }
    /// The tallest the open pill's body grows before it scrolls: six tenths of the thread's height, at most 480 pt.
    private var bodyLimit: CGFloat { min(room.visibleHeight * 0.6, 480) }
    private var kind: StatusPillKind? { Self.kind(state: presence.state, running: carried?.running == true) }

    /// What the live pill says, or nil when there is no pill: `waiting` while the agent watches, `working` while it works
    /// or the thread still holds its running block.
    static func kind(state: AgentState, running: Bool) -> StatusPillKind? {
        switch state {
        case .waiting: .waiting
        case .working: .working
        case .idle: running ? .working : nil
        }
    }

    /// The live pill's word for `kind`.
    static func word(_ kind: StatusPillKind) -> String { kind == .waiting ? "waiting" : "working" }

    /// The room the float takes above the thread's foot, which the thread's end keeps clear: the pill and, with a cause, its line.
    static func height(_ kind: StatusPillKind?, cause: Bool) -> CGFloat {
        kind == nil ? 0 : StatusPillKind.height + Spacing.x2 + (cause ? causeHeight : 0)
    }

    /// The cause line's height with its gap to the pill, at the default text size.
    private static let causeHeight: CGFloat = 20

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.x2) {
            if let kind {
                VStack(spacing: Spacing.x1) {
                    if let wake, carried != nil {
                        let name = { (id: String) in agents.agents[id]?.name ?? id }
                        Text(wake.header(name: name)).font(.caption).foregroundStyle(wake.isFailure ? WorkFormat.failureTint : .inkFaint).lineLimit(1)
                            .accessibilityLabel(wake.spoken(name: name))
                            .transition(.opacity)
                    }
                    pill(kind)
                }
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .opacity))
            }
            if showsNewest && !open {
                newest.transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
        .animation(reduced || (kind == nil && lands) ? nil : Motion.settle, value: kind)
        .animation(.smooth(duration: 0.25), value: showsNewest)
    }

    private func pill(_ kind: StatusPillKind) -> some View {
        StatusPill(kind: kind, label: Self.word(kind), open: open, grow: .up, maxOpen: 560, holding: ["working", "waiting"],
                   toggle: { if reduced { open.toggle() } else { withAnimation(Motion.grow) { open.toggle() } } },
                   identifier: "status-pill") {
            VStack(spacing: Spacing.x3) {
                LiveStatus(presence: presence) { agents.agents[$0]?.name ?? $0 }
                if let carried {
                    Hairline()
                    ScrollView {
                        WorkBody(block: carried, agentId: agentId, live: true, thought: presence.state == .working ? agents.thoughts[agentId] : nil).equatable()
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bodyHeight = $0 }
                    }
                    .defaultScrollAnchor(.bottom)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: min(bodyHeight, bodyLimit))
                    .accessibilityLabel("What the agent is doing now")
                }
            }
        }
    }

    /// The glass circle that returns to the newest message: drawn and laid out at the pill's height, so the two stand on one
    /// line with one bottom edge, and touched across at least 44 pt (the touch area reaches past its layout, as the pill's does).
    private var newest: some View {
        Button(action: toNewest) {
            Image(systemName: "chevron.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.sageText)
                .frame(width: side, height: side)
                .frostedBacking(.circle)
                .glassEffect(.regular.tint(Color.bone.opacity(0.6)).interactive(), in: .circle)
                .padding(max(0, (Self.target - side) / 2))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .padding(-max(0, (Self.target - side) / 2))
        .accessibilityLabel("Scroll to newest message")
    }

    /// The least a touch target is across.
    private static let target: CGFloat = 44
}

/// ThreadRoom is the thread's scroll geometry that changes while the keyboard or the dock moves (on every frame of the
/// keyboard's own animation): written by the thread's scroll view and read only by ThreadFloat, so ThreadView's body, and every
/// message in it, is not rebuilt on those frames (it was, about nine times a dismissal, on the main thread the composer rides
/// the keyboard from).
@MainActor
@Observable
final class ThreadRoom {
    /// The visible height of the thread, which bounds the open live pill.
    var visibleHeight: CGFloat = 600
    /// True while the newest message is more than a screen away, which brings the scroll-to-newest button.
    var farFromBottom = false
}
