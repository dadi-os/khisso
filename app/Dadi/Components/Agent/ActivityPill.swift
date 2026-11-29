import SwiftUI

/// The thread's one activity word, as thaali words it: `working` while the agent's loop runs, `waiting` once it ended
/// with a watch, nil at rest. It never names a tool, a target or a count; the agent sheet keeps the fuller facts.
enum ActivityLabel {
    /// The word for what the agent is doing, or nil at rest. A run that is both working and waiting says `working`.
    static func text(_ running: AgentRecord.Running) -> String? {
        if running.working {
            return "working"
        }
        return running.waitingOn == nil ? nil : "waiting"
    }
}

/// Thaali's activity pill, floating above the composer while the agent works or waits. Working is three flowing sage
/// dots and the word in sage text; waiting is a still, flat, outlined pill in muted text. Nothing at rest.
struct ActivityPill: View {
    /// What the open agent is running.
    let running: AgentRecord.Running
    /// The glass namespace shared with whatever splits off from the pill (the
    /// scroll-to-newest caret), so the two flow apart and back as one glass.
    let glass: Namespace.ID

    /// The pill's height, which the caret beside it matches.
    static let height: CGFloat = 40

    var body: some View {
        ZStack {
            if let label = ActivityLabel.text(running) {
                let working = running.working
                HStack(spacing: Spacing.x2) {
                    if working {
                        ProcessingMark()
                    }
                    Text(label)
                        .font(.callout.weight(.semibold))
                        .tracking(0.3)
                        .lineLimit(1)
                        .foregroundStyle(working ? Color.sageText : .inkMuted)
                        .contentTransition(.opacity)
                }
                .padding(.leading, working ? Spacing.x3 : Spacing.x4)
                .padding(.trailing, Spacing.x4)
                .frame(height: Self.height)
                .overlay(Capsule().strokeBorder(working ? Color.sageLine.opacity(0.6) : Color.inkFaint.opacity(0.3), lineWidth: 1))
                .glassEffect(.regular.tint(Color.bone.opacity(0.6)), in: .capsule)
                .glassEffectID("activity", in: glass)
                .shadow(color: .black.opacity(working ? 0.08 : 0), radius: 10, y: 3)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityAddTraits(.updatesFrequently)
                .transition(.opacity.combined(with: .offset(y: 4)))
            }
        }
        .animation(Motion.settle, value: ActivityLabel.text(running))
        .allowsHitTesting(false)
    }
}
