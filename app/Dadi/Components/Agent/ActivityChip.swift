import SwiftUI

/// ActivityChip is the thread's one status, drawn as thaali's `ActivityChip` draws it: a soft glass pill above the composer.
/// While the agent's loop runs it shows `ProcessingMark`'s three flowing dots and the word `working` in sage; while the agent
/// watches something it is a still, quieter pill that says only `waiting`. It never names a tool, a thought or a target, and
/// Stopped is not one of its states (the agent's sheet says it). It rises in with the slow ease and leaves
/// lower; the word cross-fades when it changes. Custom because Apple has no status pill; the glass is the system's.
struct ActivityChip: View {
    /// The glass namespace the thread's scroll-to-newest button shares, so it can grow out of the chip.
    var glass: Namespace.ID?
    @Namespace private var own
    /// What Hath says the agent is doing.
    let state: AgentState

    @ScaledMetric(relativeTo: .footnote) private var scale = 1.0
    /// The chip's height, which the thread's scroll-to-newest button shares so the two sit level; it grows with the text size.
    static let height: CGFloat = 44
    @ScaledMetric(relativeTo: .subheadline) private var height = ActivityChip.height

    /// The word for `state`, or nil when the chip is not shown: `working` while the loop runs, `waiting` while it watches.
    static func label(_ state: AgentState) -> String? {
        switch state {
        case .working: "working"
        case .waiting: "waiting"
        case .idle, .stopped: nil
        }
    }

    var body: some View {
        ZStack {
            if let label = Self.label(state) {
                chip(label)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 6)).combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .offset(y: 4)).combined(with: .scale(scale: 0.96))
                    ))
            }
        }
        .animation(Motion.settle, value: Self.label(state))
    }

    private func chip(_ label: String) -> some View {
        let working = state == .working
        let leading: CGFloat = working ? 14 : 18
        let trailing: CGFloat = 18
        return HStack(spacing: Spacing.x2) {
            if working { ProcessingMark(scale: scale) }
            Text(label)
                .font(.subheadline.weight(.medium))
                .tracking(0.4)
                .foregroundStyle(working ? Color.sageText : .inkMuted)
                .id(label)
                .transition(.opacity.combined(with: .offset(y: 3)))
        }
        .animation(Motion.fast, value: label)
        .padding(.leading, leading)
        .padding(.trailing, trailing)
        .frame(height: height)
        .overlay(Capsule().strokeBorder(working ? Color.sageLine.opacity(0.6) : Color.inkFaint.opacity(0.28), lineWidth: 1))
        .glassEffect(.regular.tint(Color.bone.opacity(0.6)), in: .capsule)
        .glassEffectID("activity-chip", in: glass ?? own)
        .shadow(color: .black.opacity(working ? 0.08 : 0.04), radius: working ? 8 : 2, y: working ? 3 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
