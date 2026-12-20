import AVFoundation
import SwiftUI

/// The scanner's frame: dashes in dadi's sage march slowly around a breathing
/// square; an accepted code turns it solid and fills it with a check.
struct Reticle: View {
    let accepted: Bool

    @State private var marching = false
    @State private var breathe = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .fill(.sage.opacity(accepted ? 0.35 : 0))
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .strokeBorder(accepted ? Color.sageLine : .sageLine.opacity(0.95), style: StrokeStyle(lineWidth: accepted ? 6 : 4, lineCap: .round, dash: accepted ? [] : [20, 14], dashPhase: marching ? -68 : 0))
                .shadow(color: .black.opacity(0.35), radius: 14)
            Image(systemName: "checkmark")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(.white)
                .opacity(accepted ? 1 : 0)
                .scaleEffect(accepted ? 1 : 0.4)
                .symbolEffect(.bounce, value: accepted)
        }
        .frame(width: 264, height: 264)
        .scaleEffect(accepted ? 1.04 : (breathe ? 1.015 : 0.985))
        .dadiAnimation(Motion.pop, value: accepted)
        .ambient(.linear(duration: 2.2).repeatForever(autoreverses: false), $marching)
        .ambient(Motion.breath, $breathe)
        .accessibilityHidden(true)
    }
}
