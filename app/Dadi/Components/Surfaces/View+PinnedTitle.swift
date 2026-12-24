import SwiftUI

extension View {
    /// A page titled by a small bold `title` pinned at the top left of the bar, beside its trailing buttons, at rest and while
    /// scrolling: no large title and no collapse. The bar draws no background band, and content dissolves under it through the
    /// soft scroll-edge effect. All native toolbar API (the system title is removed and the title is the leading item); pages
    /// adopt it one by one.
    func pinnedLeadingTitle(_ title: String) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(title)
                        .font(.title.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize()
                        .contentTransition(.opacity)
                        .dadiAnimation(Motion.fast, value: title)
                        .accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarLeading) { HealthLights() }
                    .sharedBackgroundVisibility(.hidden)
            }
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .scrollEdgeEffectStyle(.soft, for: .top)
    }
}
