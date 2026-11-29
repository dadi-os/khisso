import SwiftUI

/// What an opening wake shows until all of it has been read: a message, a turn with its
/// thinking and calls, and a reply, in the shapes the entries will take.
struct WakeSkeleton: View {
    @State private var dim = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            VStack(alignment: .leading, spacing: Spacing.x1) {
                bar(width: 90, height: 10, radius: 5)
                bar(width: 230, height: 44, radius: 14)
            }
            HStack(alignment: .top, spacing: Spacing.x2) {
                Hairline(axis: .vertical)
                VStack(alignment: .leading, spacing: Spacing.x2) {
                    bar(width: 80, height: 10, radius: 5)
                    bar(width: nil, height: 12, radius: 6)
                    bar(width: 200, height: 12, radius: 6)
                    bar(width: 140, height: 12, radius: 6)
                    bar(width: 180, height: 12, radius: 6)
                }
            }
            VStack(alignment: .trailing, spacing: Spacing.x1) {
                bar(width: 70, height: 10, radius: 5)
                bar(width: 200, height: 32, radius: 14)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .opacity(dim ? 0.5 : 1)
        .ambient(Motion.breath, $dim)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading wake")
    }

    private func bar(width: CGFloat?, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.sageLine.opacity(0.3))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}
