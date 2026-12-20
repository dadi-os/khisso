import SwiftUI

/// An animated ring for a percentage, sage until it runs hot.
struct SystemRing: View {
    let title: String
    let percent: Double
    /// The ring's width and height.
    var diameter: CGFloat = 74

    var body: some View {
        VStack(spacing: Spacing.x2) {
            ZStack {
                Circle().stroke(.sage.opacity(0.16), lineWidth: diameter / 8.2)
                Circle()
                    .trim(from: 0, to: percent / 100)
                    .stroke(percent > 85 ? Color.danger : percent > 65 ? .clay : .sageDeep, style: StrokeStyle(lineWidth: diameter / 8.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .dadiAnimation(Motion.settle, value: percent)
                Text("\(Int(percent.rounded()))%")
                    .font(.fitted(diameter / 5, weight: .bold).monospacedDigit())
                    .foregroundStyle(.ink)
                    .contentTransition(.numericText())
            }
            .frame(width: diameter, height: diameter)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(Int(percent)) percent used")
    }
}
