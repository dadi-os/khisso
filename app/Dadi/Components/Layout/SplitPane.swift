import SwiftUI

/// Two panes side by side with a hairline between them, the leading pane taking `leadingShare` of the width: the one split
/// every landscape page is built from.
struct SplitPane<Leading: View, Trailing: View>: View {
    let leadingShare: CGFloat
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    /// - Parameter leadingShare: the fraction of the width the leading pane takes, 0.5 by default.
    init(leadingShare: CGFloat = 0.5, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leadingShare = leadingShare
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                leading.frame(width: proxy.size.width * leadingShare)
                Rectangle().fill(.rule).frame(width: 1)
                trailing.frame(maxWidth: .infinity)
            }
        }
    }
}
