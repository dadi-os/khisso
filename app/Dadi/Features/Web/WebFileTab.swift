import SwiftUI

/// A file tab in the workspace popover's slot: the file popover's pages, starting at the tab's place. Tapping a folder or
/// a file looks at it, pushed with a back swipe, and moves nothing; Move tab here, on a held row or the held title, is
/// the one act that moves the tab. When the place changes the pages start again from it. A place that was removed moves
/// the tab to the folder that held it. The tabs button returns to the list. A pane of a composed tab carries the layout
/// key in the bar, which jumps to another pane.
struct WebFileTab: View {
    let store: WebStore
    let tab: WebTab
    /// Shows another tab: a pane of the composed tab this one is in.
    let show: (WebTab) -> Void
    /// Returns to the list of tabs.
    let list: () -> Void

    @State private var path: [FileLink] = []

    var body: some View {
        let now = store.current(tab)
        if let place = now.file {
            NavigationStack(path: $path) {
                FileScreen(link: place, picked: nil, open: { path.append($0) })
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(action: list) { Label("Tabs", systemImage: "square.on.square") }.accessibilityIdentifier("web-tabs")
                        }
                        if let composed = store.composed(holding: now) {
                            ToolbarItem(placement: .topBarTrailing) { WebPaneKey(composed: composed, current: now.id, show: show) }
                        }
                    }
                    .navigationDestination(for: FileLink.self) { next in FileScreen(link: next, picked: nil, open: { path.append($0) }) }
                    .id(place.path)
            }
            .fileLinks()
            .environment(\.fileTab, FileTabPlace(
                place: place,
                pinned: now.pinned ? WebTab.plainPath(now.pinnedPath).map { FileLink(path: $0, folder: place.folder) } : nil,
                move: { link in Task { await store.setPlace(of: now, to: link.path) } },
                pin: { Task { await store.pinHere(now) } },
                home: { Task { await store.returnHome(now) } },
                back: { path = [] }
            ))
            .onChange(of: place.path) { path = [] }
        }
    }
}
