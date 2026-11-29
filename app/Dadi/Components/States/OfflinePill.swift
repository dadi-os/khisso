import SwiftUI

/// The one notice for dadi being out of reach while Home stays on screen: a
/// glass pill saying what is shown is what dadi last reported, and when.
struct OfflinePill: View {
    /// When dadi stopped answering.
    let since: Date

    @State private var turning = false

    var body: some View {
        HStack(spacing: Spacing.x2) {
            ZStack {
                Circle()
                    .strokeBorder(Color.inkFaint, style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 3]))
                    .frame(width: 15, height: 15)
                    .rotationEffect(.degrees(turning ? 360 : 0))
                Circle()
                    .strokeBorder(Color.inkFaint, style: StrokeStyle(lineWidth: 1.2, dash: [1.5, 1.5]))
                    .frame(width: 5, height: 5)
            }
            Text("dadi is offline").font(.footnote.weight(.semibold)).foregroundStyle(.ink)
            TimelineView(.periodic(from: since, by: 30)) { context in
                Text("\(since, format: .relative(presentation: .named, unitsStyle: .abbreviated)) · reconnecting")
                    .font(.footnote)
                    .foregroundStyle(.inkFaint)
                    .id(context.date)
            }
        }
        .padding(.horizontal, Spacing.x3)
        .padding(.vertical, Spacing.x2)
        .glassEffect(.regular, in: .capsule)
        .ambient(.linear(duration: 24).repeatForever(autoreverses: false), $turning)
        .accessibilityElement(children: .combine)
    }
}
