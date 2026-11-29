import SwiftUI

/// Loading rows in the shape of the list that is coming: rounded bars a light
/// sweeps across, still under Reduce Motion.
struct SkeletonRows: View {
    /// How many placeholder rows to draw.
    let count: Int
    /// Height of one row.
    var height: CGFloat = 64

    var body: some View {
        VStack(spacing: Spacing.x2) {
            ForEach(0..<count, id: \.self) { _ in
                SkeletonBar(radius: Radius.panel).frame(height: height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}
