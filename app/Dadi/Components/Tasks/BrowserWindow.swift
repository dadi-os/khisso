import SwiftUI

/// A browser drawn as a window: a bar with three dots and an address pill showing only the active tab's
/// address, then the live page. `compact` is the small pin in a thread; the task card uses the larger one.
struct BrowserWindow: View {
    /// The id of the browser whose live picture to show.
    let browserId: Int
    /// The active tab's address, as Nas reports it.
    let address: String?
    var compact = false
    /// The window's corner radius: a chip's, or the card's where the window is the card itself.
    var radius: CGFloat = Radius.chip
    /// Draws the window's own outline; off where the window is a card's whole face.
    var outlined = true

    private var textSize: CGFloat { compact ? 10 : 12 }
    private var dot: CGFloat { compact ? 5 : 6 }

    var body: some View {
        VStack(spacing: 0) {
            bar
            BrowserView(browserId: browserId, cornerRadius: 0)
        }
        .background(.boneRaised, in: .rect(cornerRadius: radius, style: .continuous))
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .overlay { if outlined { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.sageLine.opacity(0.7), lineWidth: 1) } }
    }

    private var bar: some View {
        HStack(spacing: Spacing.x1) {
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(Color.sageLine).frame(width: dot, height: dot) }
            }
            HStack(spacing: Spacing.x1) {
                Image(systemName: "lock.fill").font(.fitted(textSize - 2))
                Text(PinnedTasks.pageAddress(address)).font(.fitted(textSize)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.inkMuted)
            .padding(.horizontal, Spacing.x1)
            .frame(height: compact ? 18 : 24)
            .background(.bone, in: .capsule)
        }
        .padding(.horizontal, Spacing.x2)
        .frame(height: compact ? 26 : 34)
    }
}
