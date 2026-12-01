import SwiftUI

/// A wake's outcome as plain type after a still dot, as Thaali's `Outcome`: running in sage, waiting in tide, yielded quiet and
/// failed in the late colour. The dot does not pulse: a looping animation inside rows that open and close is what made the
/// timeline's marks drift.
struct OutcomeWord: View {
    let outcome: WakeOutcome

    var body: some View {
        HStack(spacing: Spacing.x1) {
            Circle().fill(dot).frame(width: 6, height: 6)
            Text(WakeFormat.label(outcome)).font(.caption.weight(.medium))
        }
        .foregroundStyle(outcome == .failed ? Color.lateInk : outcome == .running ? Color.sageText : .inkMuted)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var dot: Color {
        switch outcome {
        case .running: .sage
        case .waiting: .tide
        case .yielded: .inkFaint.opacity(0.7)
        case .failed: .lateInk
        }
    }
}
