import SwiftUI

/// The popover a workspace row pulls up, in the app's page-popover language (grabber, the field held still behind, a swipe
/// down closes it, no Close or Done): the workspace's tabs, and, once a tab opens, that tab's page in the same slot at the
/// large detent. A page is laid out above one bottom bar, so nothing overlaps it, and the popover covers the tab bar and the
/// Talk to Dadi dock, so the composer cannot meet the page or the bar.
struct WebAreaSheet: View {
    let store: WebStore
    let area: WebArea
    /// False while dadi is out of reach.
    let online: Bool

    @State private var viewing: String?
    @State private var detent: PresentationDetent
    @Environment(\.scenePhase) private var scenePhase

    /// - Parameters:
    ///   - opening: the tab whose page shows at first, for a scene that starts there; nil starts at the list.
    init(store: WebStore, area: WebArea, online: Bool, opening: String? = nil) {
        (self.store, self.area, self.online) = (store, area, online)
        _viewing = State(initialValue: opening)
        _detent = State(initialValue: opening == nil ? .medium : .large)
    }

    /// The tab on show, while it is still in the tree.
    private var viewed: WebTab? { viewing.flatMap { id in store.tabs(in: area).first { $0.id == id } } }

    private var detents: Set<PresentationDetent> { viewed == nil ? [.medium, .large] : [.large] }

    var body: some View {
        Group {
            if let viewed {
                WebTabViewer(store: store, area: area, tab: viewed, show: { viewing = $0.id }, list: { viewing = nil })
            } else {
                WebTabList(store: store, area: area, online: online) { tab in
                    viewing = tab.id
                    if tab.place == .local { Task { _ = await store.light(tab) } }
                }
            }
        }
        .presentationDetents(detents, selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
        .interactiveDismissDisabled(viewed != nil)
        .onChange(of: viewed?.id) { _, id in if id != nil { detent = .large } }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            Task { await store.saveSignIns() }
            store.lockSignIn()
        }
        .onDisappear { Task { await store.saveSignIns() } }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(180))
                await store.saveSignIns()
            }
        }
    }
}
