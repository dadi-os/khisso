import SwiftUI

/// What an opening work block shows until its entries are read, as Thaali's: a still block of three lines per model call it made,
/// at most four, behind a rule, so the row opens to about the height it will keep.
struct WorkSkeleton: View {
    /// How many entry blocks to draw.
    let blocks: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            ForEach(0..<blocks, id: \.self) { _ in
                HStack(alignment: .top, spacing: Spacing.x3) {
                    Hairline(axis: .vertical)
                    VStack(alignment: .leading, spacing: Spacing.x2) {
                        bar(maxWidth: 90)
                        bar(maxWidth: .infinity)
                        bar(maxWidth: 200)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading work")
    }

    private func bar(maxWidth: CGFloat) -> some View {
        SkeletonBar(radius: 6).frame(maxWidth: maxWidth, minHeight: 12, maxHeight: 12)
    }
}
