import SwiftUI

/// The thread's one activity word, as thaali words it: `working` while the agent's loop runs, `waiting` while it watches
/// something, nil otherwise. It never names a tool, a target or a count; the bar's subtitle and the sheet say more.
enum ActivityLabel {
    /// The word for what the agent is doing, or nil when it is not working or waiting.
    static func text(_ state: AgentState) -> String? {
        switch state {
        case .working: "working"
        case .waiting: "waiting"
        case .idle, .stopped: nil
        }
    }
}

/// What the pill says: the agent's one status line and the look it has.
struct ActivityLine: Equatable {
    /// How the line reads.
    enum Kind: Equatable {
        /// Running a tool step: the comet and the travelling ring of light.
        case working
        /// Thinking, or showing its live thought: the flow and the sweep of light.
        case thinking
        /// Watching for something; the target lives in the sheet and the hold menu.
        case waiting
        /// Stopped by Ankur.
        case stopped
        /// Its answer is past its time.
        case overdue
    }

    let kind: Kind
    /// One line, truncated, never wrapped.
    let text: String

    /// The line for an agent's presence, or nil at rest. A live thought is shown while it thinks; a working agent shows what Hath
    /// says it is doing ("Reading gradescope.com"), and "Thinking" until it says more. Waiting says only "Waiting".
    static func of(_ presence: Presence, thought: String?, overdue: Bool) -> ActivityLine? {
        if overdue { return ActivityLine(kind: .overdue, text: "Answer overdue") }
        switch presence.state {
        case .working:
            let thinking = thought != nil || presence.activity == nil || presence.activity == "Thinking"
            if let thought, !thought.isEmpty {
                return ActivityLine(kind: .thinking, text: thought.split(whereSeparator: \.isNewline).first.map(String.init) ?? thought)
            }
            return ActivityLine(kind: thinking ? .thinking : .working, text: presence.activity ?? "Thinking")
        case .waiting: return ActivityLine(kind: .waiting, text: "Waiting")
        case .stopped: return ActivityLine(kind: .stopped, text: "Stopped")
        case .idle: return nil
        }
    }
}

/// The status pill floating above the composer: Thaali's lane pill. While the agent works, LaneMark's comet beside its one-line
/// activity under a 1 pt conic ring of light turning round the capsule every 1.1 s; while it thinks, the flow under a sweep of
/// sage (a 45 percent band at 22 percent) crossing every 1.5 s. Waiting, stopped and overdue are still. Custom because Apple
/// has no status pill; the glass is the system's. The mark sits on the text's x-height centre at every Dynamic Type size.
struct ActivityPill: View {
    /// What the pill says, or nil for nothing.
    let line: ActivityLine?
    /// The glass namespace shared with whatever splits off from the pill (the
    /// scroll-to-newest caret), so the two flow apart and back as one glass.
    let glass: Namespace.ID

    /// The pill's height at the default text size, which the caret beside it matches.
    static let height: CGFloat = 40

    @ReducedMotion private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .callout) private var scale = 1.4

    private var tint: Color {
        switch line?.kind {
        case .working, .thinking: .sageText
        case .overdue: .lateInk
        default: .inkMuted
        }
    }

    /// The mark's vertical centre against the text's x-height centre: the baseline guide sits half an x-height below it.
    private var xHeight: CGFloat { UIFont.preferredFont(forTextStyle: .callout).xHeight }

    var body: some View {
        ZStack {
            if let line {
                pill(line)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
        }
        .animation(Motion.settle, value: line)
    }

    private func mark(_ line: ActivityLine) -> some View {
        LaneMark(thinking: line.kind == .thinking)
            .scaleEffect(scale)
            .frame(width: ProcessingMark.size.width * scale, height: ProcessingMark.size.height * scale)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + xHeight / 2 }
    }

    private func pill(_ line: ActivityLine) -> some View {
        let live = line.kind == .working || line.kind == .thinking
        let edge: Color = live ? Color.sageLine.opacity(0.35) : Color.inkFaint.opacity(0.3)
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
            if live { mark(line) }
            Text(line.text)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(tint)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.vertical, Spacing.x2)
        .frame(minHeight: Self.height)
        .overlay { light(line.kind) }
        .overlay(Capsule().strokeBorder(edge, lineWidth: 1))
        .glassEffect(.regular.tint(Color.bone.opacity(0.6)), in: .capsule)
        .glassEffectID("activity", in: glass)
        .shadow(color: .black.opacity(live ? 0.08 : 0), radius: 10, y: 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.text)
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// The light on the capsule: the ring while working, the sweep while thinking, a still ring under Reduce Motion.
    @ViewBuilder
    private func light(_ kind: ActivityLine.Kind) -> some View {
        switch kind {
        case .working:
            if reduceMotion {
                Capsule().strokeBorder(ring(at: 0.3), lineWidth: 1)
            } else {
                KeyframeAnimator(initialValue: 0.0, repeating: true) { turn in
                    Capsule().strokeBorder(ring(at: turn), lineWidth: 1)
                } keyframes: { _ in
                    LinearKeyframe(1.0, duration: 1.1)
                }
            }
        case .thinking:
            if reduceMotion {
                EmptyView()
            } else {
                KeyframeAnimator(initialValue: 0.0, repeating: true) { pass in
                    GeometryReader { proxy in
                        let band = proxy.size.width * 0.45
                        LinearGradient(colors: [.clear, Color.sage.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: band)
                            .offset(x: -band + pass * (proxy.size.width + band))
                    }
                    .clipShape(.capsule)
                } keyframes: { _ in
                    LinearKeyframe(1.0, duration: 1.5)
                }
            }
        default:
            EmptyView()
        }
    }

    /// A ring of sage light: a bright arc about a third of the way round, the rest at a faint trace, turned by `turn` (0 to 1).
    private func ring(at turn: Double) -> AngularGradient {
        AngularGradient(stops: [
            .init(color: Color.sageDeep.opacity(0.12), location: 0),
            .init(color: Color.sageDeep.opacity(0.12), location: 0.55),
            .init(color: Color.sageDeep.opacity(0.95), location: 0.95),
            .init(color: Color.sageDeep.opacity(0.12), location: 1),
        ], center: .center, angle: .degrees(turn * 360))
    }
}
