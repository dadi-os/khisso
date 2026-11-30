import SwiftUI

/// TalkToDadiBar puts the Talk to Dadi capsule on a tab's root page, as the page's own bottom bar just above the tab bar,
/// instead of the tab bar's accessory. The accessory belongs to the tab bar controller, so it never moved with a push and
/// came back on its own after a pop; as part of the root page the capsule slides away with the page when a thread is pushed
/// (as the tab bar hides) and returns with it on the pop, following a back swipe. A pushed page never has it. It stays off
/// in landscape, where Talk to Dadi is the bar's button, and hides while the composer over the page has taken its place.
struct TalkToDadiBar: ViewModifier {
    let router: RouterDock
    /// True while any router run is in flight.
    let active: Bool
    /// False while dadi is out of reach.
    let online: Bool
    /// False in landscape.
    let shown: Bool

    func body(content: Content) -> some View {
        content.safeAreaBar(edge: .bottom) {
            if shown {
                RouterDockBar(dock: router, active: active, online: online)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .denseDynamicType()
                    .padding(.horizontal, Spacing.x4)
                    .padding(.bottom, Spacing.x2)
                    .opacity(router.composing ? 0 : 1)
            }
        }
    }
}

extension View {
    /// The Talk to Dadi capsule as this tab root's bottom bar.
    func talkToDadiBar(_ router: RouterDock, active: Bool, online: Bool, shown: Bool) -> some View {
        modifier(TalkToDadiBar(router: router, active: active, online: online, shown: shown))
    }
}
