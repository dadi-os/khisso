import SwiftUI

/// The Checklist's loading shape: four task rows.
struct ChecklistSkeleton: View {
    var body: some View {
        VStack(spacing: Spacing.x3) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: Spacing.x3) {
                    SkeletonBar(radius: 11).frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: Spacing.x1) {
                        SkeletonBar(radius: 5).frame(height: 12)
                        SkeletonBar(radius: 5).frame(width: 120, height: 9)
                    }
                }
            }
        }
        .accessibilityLabel("Loading")
    }
}
