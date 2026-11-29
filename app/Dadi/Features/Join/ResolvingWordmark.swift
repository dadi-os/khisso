import AVFoundation
import SwiftUI

/// દાદી resolving one cluster at a time out of a soft blur.
struct ResolvingWordmark: View {
    let size: CGFloat
    var color: Color = .sageDeep
    @State private var shown = false

    private let clusters = ["દા", "દી"]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(clusters.enumerated()), id: \.offset) { index, cluster in
                Text(cluster)
                    .font(.wordmark(size))
                    .foregroundStyle(color)
                    .opacity(shown ? 1 : 0)
                    .blur(radius: shown ? 0 : 14)
                    .scaleEffect(shown ? 1 : 0.86, anchor: .bottom)
                    .offset(y: shown ? 0 : 10)
                    .dadiAnimation(.smooth(duration: 0.9).delay(0.15 + Double(index) * 0.22), value: shown)
            }
        }
        .inkCentered(.word, size: size)
        .accessibilityLabel("dadi")
        .onAppear { shown = true }
    }
}
