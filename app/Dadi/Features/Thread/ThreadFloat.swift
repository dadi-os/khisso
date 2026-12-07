import SwiftUI

/// ThreadFloat is what floats just above a thread's composer or dock: the live status pill and the scroll-to-newest button,
/// side by side in one centred row so they can never overlap, at one shared height. It is an overlay on the messages, not part
/// of the bottom bar, so it appearing or leaving never changes the bar's height or the list's insets. The button is a plain
/// 44 pt glass circle with a chevron that scales and fades in and out. Only the pill and the button take touches.
///
/// The live pill (StatusPill) says `working` with the three flowing dots while the agent works (or while the thread still
/// holds its running block), and `waiting`, still and quieter, while it watches; nothing at rest. A tap grows it up over the thread, its face staying where it was, into everything the agent is
/// thinking and doing now, live, following its newest line unless the reader scrolled up. When the block stops, the pill
/// leaves the composer and lands in the thread as the block's pill (WorkBlockRow, matched by `flight`) while the thread rests
/// at its end; scrolled up, it simply goes.
struct ThreadFloat: View {
    let agentId: String
    /// What Hath says the agent is doing.
    let state: AgentState
    /// The block the agent works in now, as the thread holds it.
    let running: WorkBlock?
    /// The block that last landed in the thread; while Hath's presence still says working after it, the pill stays gone.
    let landed: String?
    /// The pill is open.
    @Binding var open: Bool
    /// The namespace the pill flies in, and whether it flies (the thread rests at its end and motion is on).
    let flight: Namespace.ID
    let flies: Bool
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

    /// What the live pill says, or nil when there is no pill: `working` while the agent works or the thread still holds its
    /// running block, `waiting` while it watches.
    static func kind(state: AgentState, running: Bool, landed: Bool) -> StatusPillKind? {
        if running { return .working }
        switch state {
        case .waiting: return .waiting
        case .working: return landed ? nil : .working
        case .idle: return nil
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.x2) {
            if let kind = Self.kind(state: state, running: running != nil, landed: landed != nil) {
                pill(kind)
                    .matchedGeometryEffect(id: flies && running != nil ? WorkBlockRow.flightId(running!.id) : "live-pill", in: flight)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .opacity))
            }
            if showsNewest && !open {
                newest.transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
        .animation(reduced ? nil : Motion.settle, value: Self.kind(state: state, running: running != nil, landed: landed != nil))
        .animation(.smooth(duration: 0.25), value: showsNewest)
    }

    private func pill(_ kind: StatusPillKind) -> some View {
        StatusPill(kind: kind, label: kind == .working ? "working" : "waiting", open: open && running != nil, grow: .up, maxOpen: 560,
                   toggle: running == nil ? nil : { if reduced { open.toggle() } else { withAnimation(Motion.grow) { open.toggle() } } },
                   identifier: "status-pill") {
            if let running {
                ScrollView {
                    WorkBody(block: running, agentId: agentId, live: true, thought: agents.thoughts[agentId]).equatable()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bodyHeight = $0 }
                }
                .defaultScrollAnchor(.bottom)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(bodyHeight, bodyLimit))
                .accessibilityLabel("What the agent is doing now")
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
