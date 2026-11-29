import SwiftUI

/// Month's loading shape: the grid of tiles.
struct MonthSkeleton: View {
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x1), count: 7), spacing: Spacing.x1) {
            ForEach(0..<35, id: \.self) { _ in SkeletonBar(radius: 10).frame(height: 96) }
        }
        .accessibilityLabel("Loading")
    }
}
