import SwiftUI

/// Day's loading shape: hour lines with three plan blocks.
struct DayTimelineSkeleton: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { _ in
                    Hairline().padding(.leading, 60)
                    Spacer(minLength: 0)
                }
            }
            SkeletonBar(radius: 12).frame(height: 52).padding(.leading, 64).offset(y: 46)
            SkeletonBar(radius: 12).frame(height: 84).padding(.leading, 64).offset(y: 140)
            SkeletonBar(radius: 12).frame(height: 40).padding(.leading, 64).offset(y: 270)
        }
        .frame(height: 380)
        .accessibilityLabel("Loading")
    }
}
