import SwiftUI

/// The shared look for a view with nothing to show yet, matching thaali's
/// states: a still dashed ring, a caps label, and one quiet line.
struct EmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: Spacing.x3) {
            ZStack {
                Circle()
                    .strokeBorder(Color.sageLine, style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
                    .frame(width: 56, height: 56)
                Circle()
                    .strokeBorder(Color.sage, lineWidth: 1.5)
                    .frame(width: 12, height: 12)
            }
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(.sageDeep)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.inkFaint)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
