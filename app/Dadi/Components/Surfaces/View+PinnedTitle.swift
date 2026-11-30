import SwiftUI

extension View {
    /// A page whose title stays light as it scrolls: the large inline title at rest settles into the bar's small title with
    /// the system's own transition, the bar draws no background band, and content dissolves under it through the soft
    /// scroll-edge effect instead of being cut by a bar. All native toolbar API; pages adopt it one by one.
    func pinnedTitle() -> some View {
        toolbarTitleDisplayMode(.inlineLarge)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .scrollEdgeEffectStyle(.soft, for: .top)
    }
}
