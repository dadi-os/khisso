import SwiftUI
import UIKit

/// The ellipsis at the island's end: the page's moves (reload, back, forward), its address (copy, share), then the tab's own lines:
/// Pin or Unpin, for a pinned tab that wandered Return to pin and Update pinned tab, and last Unload (a loaded page) or Delete (an
/// unloaded pointer). The same lines a hold on a row offers. A pane of a composed tab has no Pin, Unload or Delete of its own.
struct WebPageMenu: View {
    let store: WebStore
    /// The tab, as the tree holds it now.
    let tab: WebTab
    /// Whether the tab is a pane of a composed tab: it is pinned, unloaded and deleted only as a whole, from its row.
    var pane = false
    /// Unloads or deletes the tab.
    let finish: (WebTabEnd) -> Void
    /// The height of the button, which is also its width.
    let size: CGFloat

    private var page: WebPageController? { store.pages[tab.id] }

    var body: some View {
        Menu {
            if let page {
                Button(page.state.loading ? "Stop" : "Reload", systemImage: page.state.loading ? "xmark" : "arrow.clockwise") { page.state.loading ? page.stop() : page.reload() }
                Button("Back", systemImage: "chevron.backward") { page.goBack() }.disabled(!page.state.canGoBack)
                Button("Forward", systemImage: "chevron.forward") { page.goForward() }.disabled(!page.state.canGoForward)
                Divider()
            }
            if let url = page?.state.url ?? tab.url.flatMap(URL.init(string:)) {
                Button("Copy address", systemImage: "link") { UIPasteboard.general.string = url.absoluteString; Health.shared.say("Copied") }
                ShareLink(item: url)
                Divider()
            }
            if !pane { Button(tab.pinned ? "Unpin" : "Pin", systemImage: tab.pinned ? "pin.slash" : "pin") { store.setPinned(tab, !tab.pinned) } }
            if tab.pinned && store.isAway(tab) {
                Button("Return to pin", systemImage: "arrow.uturn.backward") { store.returnToPin(tab) }
                Button("Update pinned tab", systemImage: "pin.circle") { store.updatePin(tab) }
            }
            if !pane {
                let end = WebTabEnd(loaded: store.isLoaded(tab))
                Button(end.title, systemImage: end.symbol, role: end == .delete ? .destructive : nil) { finish(end) }
            }
        } label: {
            Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page menu")
        .accessibilityIdentifier("Page menu")
    }
}
