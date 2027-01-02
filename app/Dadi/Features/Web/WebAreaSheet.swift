import SwiftUI

/// The popover a workspace row pulls up, in the app's page-popover language (grabber, the field held still behind, a swipe
/// down closes it, no Close or Done): the workspace's tabs, and, once a tab opens, that tab in the same slot at the
/// large detent, as what it is: a page, a file tab's files, a terminal. A composed tab's pane opens the same way, one
/// pane at a time, with the layout key on its page to jump to another. Nothing is stacked on the popover. A write the
/// box refused, or did not get, says so at the foot until the next act; the list shows what the box has. A page is laid out above one bottom bar, so nothing overlaps it, and the popover covers the tab bar and the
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
    private var viewed: WebTab? { viewing.flatMap { id in store.opens(in: area).first { $0.id == id } } }

    /// Shows tab `id`'s page (or the list for nil) and, for a page, takes the sheet to its large detent in the same move, so the
    /// swap of content and the growth of the sheet are one motion. The set of detents never changes, so the sheet is never rebuilt.
    private func show(_ id: String?) {
        store.writeProblem = nil
        withAnimation(reduced ? nil : Motion.settle) {
            viewing = id
            if id != nil { detent = .large }
        }
    }

    var body: some View {
        Group {
            if let viewed, viewed.isFile {
                WebFileTab(store: store, tab: viewed, show: { show($0.id) }, list: { show(nil) }).transition(.opacity)
            } else if let viewed, viewed.isTerminal {
                WebTerminalTab(store: store, tab: viewed, show: { show($0.id) }, list: { show(nil) }).transition(.opacity)
            } else if let viewed {
                WebTabViewer(store: store, area: area, tab: viewed, show: { show($0.id) }, list: { show(nil) }).transition(.opacity)
            } else {
                WebTabList(store: store, area: area, online: online, active: active) { tab in
                    show(tab.id)
                    if tab.isWeb && tab.place == .local && !tab.isBlank { Task { _ = await store.light(tab) } }
                }
                .transition(.opacity)
            }
        }
        .onDisappear { store.writeProblem = nil }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
        .onChange(of: viewed?.id) { _, id in
            guard let id else { return }
            active = id
        }
        .onChange(of: store.foreground) { _, id in
            guard let id else { return }
            if store.opens(in: area).contains(where: { $0.id == id }) { show(id) }
            store.takeForeground()
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            ZStack {
                if let foot = store.foot { WebNoticeBar(notice: foot) { if let action = foot.action { store.act(action) } } }
            }
            .dadiAnimation(Motion.settle, value: store.foot)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
    }
}
