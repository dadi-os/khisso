import SwiftUI

/// How a `SituationLine` reads: the dot's colour and the phrase's. `late` is for what is past its time or cannot go on.
enum SituationTone: Equatable {
    case live, wait, late, rest

    var dot: Color {
        switch self {
        case .live: .sage
        case .wait: .tide
        case .late: .lateInk
        case .rest: .inkFaint.opacity(0.7)
        }
    }
}

/// The one situation line at the top of a sheet: a 7 pt dot (a check when `done`) and one short phrase in 13.5 pt
/// medium type. Plain type, never a pill.
struct SituationLine: View {
    let tone: SituationTone
    let text: String
    /// A check stands in for the dot once the thing is done or attended.
    var done = false

    var body: some View {
        HStack(spacing: Spacing.x2) {
            if done {
                Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep)
            } else {
                Circle().fill(tone.dot).frame(width: 7, height: 7)
            }
            Text(text)
                .font(.footnote.weight(.medium))
                .foregroundStyle(tone == .late ? Color.lateInk : .ink)
        }
        .accessibilityElement(children: .combine)
    }
}
