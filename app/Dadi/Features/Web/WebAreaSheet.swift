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
    /// The tab last viewed, which the list marks.
    @State private var active: String?
    @State private var detent: PresentationDetent
    @ReducedMotion private var reduced

    /// - Parameters:
    ///   - opening: the tab whose page shows at first, for a scene that starts there; nil starts at the list.
    init(store: WebStore, area: WebArea, online: Bool, opening: String? = nil) {
        (self.store, self.area, self.online) = (store, area, online)
        _viewing = State(initialValue: opening)
        _active = State(initialValue: opening)
        _detent = State(initialValue: opening == nil ? .medium : .large)
    }

    /// The tab on show, while it is still in the tree.
    private var viewed: WebTab? { viewing.flatMap { id in store.tabs(in: area).first { $0.id == id } } }

    /// Shows tab `id`'s page (or the list for nil) and, for a page, takes the sheet to its large detent in the same move, so the
    /// swap of content and the growth of the sheet are one motion. The set of detents never changes, so the sheet is never rebuilt.
    private func show(_ id: String?) {
        withAnimation(reduced ? nil : Motion.settle) {
            viewing = id
            if id != nil { detent = .large }
        }
    }

    var body: some View {
        Group {
            if let viewed {
                WebTabViewer(store: store, area: area, tab: viewed, show: { show($0.id) }, list: { show(nil) }).transition(.opacity)
            } else {
                WebTabList(store: store, area: area, online: online, active: active) { tab in
                    show(tab.id)
                    if tab.place == .local && !tab.isBlank { Task { _ = await store.light(tab) } }
                }
                .transition(.opacity)
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
        .onChange(of: viewed?.id) { _, id in
            guard let id else { return }
            active = id
        }
        .onChange(of: store.foreground) { _, id in
            guard let id else { return }
            if store.tabs(in: area).contains(where: { $0.id == id }) { show(id) }
            store.takeForeground()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZStack {
                if let deletion = store.deletion { WebUndoBar(deletion: deletion) { Task { await store.undoDelete() } } }
            }
            .dadiAnimation(Motion.settle, value: store.deletion)
        }
    }
}
