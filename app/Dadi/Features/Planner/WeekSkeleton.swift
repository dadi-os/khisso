import SwiftUI

/// Week's loading shape: a day header row over seven columns with a few plan bars.
struct WeekSkeleton: View {
    var body: some View {
        VStack(spacing: Spacing.x2) {
            HStack(spacing: Spacing.x1) {
                ForEach(0..<3, id: \.self) { _ in SkeletonBar(radius: 8).frame(height: 36) }
            }
            HStack(alignment: .top, spacing: Spacing.x1) {
                ForEach(0..<3, id: \.self) { column in
                    VStack(spacing: Spacing.x2) {
                        SkeletonBar(radius: 9).frame(height: 44)
                        SkeletonBar(radius: 9).frame(height: 70)
                        SkeletonBar(radius: 9).frame(height: column == 1 ? 90 : 48)
                    }
                }
            }
        }
        .accessibilityLabel("Loading")
    }
}
