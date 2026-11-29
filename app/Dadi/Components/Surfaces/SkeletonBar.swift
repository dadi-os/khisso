import SwiftUI

/// One loading bar in the system's placeholder fill, sized by its caller so a view can lay out the shape of what is coming,
/// as redacted content draws it.
struct SkeletonBar: View {
    var radius: CGFloat = 10

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(.quaternary)
            .accessibilityHidden(true)
    }
}
