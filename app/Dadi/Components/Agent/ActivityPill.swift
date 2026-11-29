import SwiftUI

/// The thread's one activity label, as thaali words it: `working` with what the wake has done so far, `waiting on`
/// its targets once the wake ended with a watch, nil at rest.
enum ActivityLabel {
    /// The most targets the label names before it counts the rest.
    static let named = 2

    /// The label for what the agent is doing, or nil at rest: working with the tool-call count, or waiting on its targets.
    static func text(_ running: AgentRecord.Running, counts: WakeCounts?) -> String? {
        if running.working {
            let calls = counts?.toolCalls ?? 0
            return calls > 0 ? "working · \(calls) tool \(calls == 1 ? "call" : "calls")" : "working"
        }
        guard let waiting = running.waitingOn else { return nil }
        let more = waiting.targets.count - named
        return "waiting on \(waiting.targets.prefix(named).joined(separator: ", "))\(more > 0 ? " +\(more)" : "")"
    }
}

/// Thaali's activity pill: soft glass floating above the composer while the agent works or waits, the one place a
/// thread shows what its agent is doing. Working runs the sheen on the pill itself; waiting is the same glass at
/// rest.
struct ActivityPill: View {
    let running: AgentRecord.Running
    /// What the running wake has done so far.
    let counts: WakeCounts?
    /// The glass namespace shared with whatever splits off from the pill (the
    /// scroll-to-newest caret), so the two flow apart and back as one glass.
    let glass: Namespace.ID

    /// The pill's height, which the caret beside it matches.
    static let height: CGFloat = 40

    var body: some View {
        ZStack {
            if let label = ActivityLabel.text(running, counts: counts) {
                Text(label)
                    .font(.callout.weight(.semibold))
                    .tracking(0.3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(running.working ? Color.sageText : .tideText)
                    .contentTransition(.numericText())
                    .padding(.horizontal, Spacing.x4)
                    .frame(height: Self.height)
                    .overlay(Capsule().strokeBorder((running.working ? Color.sageLine : Color.tide).opacity(0.48), lineWidth: 1))
                    .workingSheen(running.working, in: Capsule())
                    .glassEffect(.regular.tint(Color.bone.opacity(0.6)), in: .capsule)
                    .glassEffectID("activity", in: glass)
                    .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(.updatesFrequently)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
        }
        .animation(Motion.settle, value: ActivityLabel.text(running, counts: counts))
        .allowsHitTesting(false)
    }
}
