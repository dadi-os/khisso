import SwiftUI

/// A pointer open in WebKit, in its space's data store. The bar holds the whole chrome: the address pill (host and a lock; a
/// tap opens the address sheet to type a new one, and a thin line under it shows the load) and the menu (reload or stop, back,
/// forward, copy, share, pin, favorite, remove). The system back button returns to the list; the edge swipe belongs to the page.
/// Opening it tells Nas the pointer was lit; each change of the page is recorded once it has been still for a second.
struct WebBrowser: View {
    let store: WebStore
    let tab: WebTab
    /// The space's id, which names the data store.
    let space: String

    @State private var page: WebPageController
    @State private var typing = false
    @State private var address = ""
    @Environment(\.dismiss) private var dismiss

    init(store: WebStore, tab: WebTab, space: String) {
        self.store = store
        self.tab = tab
        self.space = space
        _page = State(initialValue: WebPageController(space: space, start: tab.url.flatMap(URL.init(string:)) ?? URL(string: "about:blank")!))
    }

    /// The tab as the tree holds it now, so its pin and favorite follow the menu.
    private var current: WebTab { store.tree?.tabs.first { $0.id == tab.id } ?? tab }

    var body: some View {
        WebPageView(controller: page)
            .ignoresSafeArea(.container, edges: .bottom)
            .overlay { failure }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .principal) { pill }
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
            .sheet(isPresented: $typing) { addressSheet.presentationDetents([.height(160)]) }
            .task {
                page.onChange = { store.report(tab, $0) }
                await store.opened(tab)
            }
    }

    @ViewBuilder
    private var failure: some View {
        if let words = page.failure {
            ContentUnavailableView {
                Label("This page didn't load", systemImage: "wifi.exclamationmark")
            } description: {
                Text(words)
            } actions: {
                Button("Reload") { page.reload() }.buttonStyle(.borderedProminent)
            }
            .background(.background)
        }
    }

    private var pill: some View {
        Button {
            address = page.state.url?.absoluteString ?? ""
            typing = true
        } label: {
            HStack(spacing: Spacing.x1) {
                if page.state.url?.scheme == "https" { Image(systemName: "lock.fill").font(.caption2) }
                Text(page.state.url?.host() ?? "New tab").font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            .padding(.horizontal, Spacing.x4)
            .frame(minHeight: 36)
            .overlay(alignment: .bottom) {
                if page.state.loading { ProgressView(value: page.progress).progressViewStyle(.linear).padding(.horizontal, Spacing.x3) }
            }
        }
        .buttonStyle(.glass)
        .accessibilityLabel("Address")
        .accessibilityValue(page.state.url?.host() ?? "")
    }

    private var menu: some View {
        GlassMenu(title: "Page menu", symbol: "ellipsis") {
            Button(page.state.loading ? "Stop" : "Reload", systemImage: page.state.loading ? "xmark" : "arrow.clockwise") { page.state.loading ? page.stop() : page.reload() }
            Button("Back", systemImage: "chevron.backward") { page.goBack() }.disabled(!page.state.canGoBack)
            Button("Forward", systemImage: "chevron.forward") { page.goForward() }.disabled(!page.state.canGoForward)
            Divider()
            if let url = page.state.url {
                Button("Copy address", systemImage: "link") { UIPasteboard.general.string = url.absoluteString }
                ShareLink(item: url)
            }
            Divider()
            Button(current.pinned ? "Unpin" : "Pin", systemImage: current.pinned ? "pin.slash" : "pin") { Task { await store.setPinned(current, !current.pinned) } }
            Button(current.favorite ? "Unfavorite" : "Favorite", systemImage: current.favorite ? "star.slash" : "star") { Task { await store.setFavorite(current, !current.favorite) } }
            Button("Remove tab", systemImage: "trash", role: .destructive) {
                Task { await store.remove(current); dismiss() }
            }
        }
    }

    /// The address sheet: a field that goes on Return; a swipe down closes it.
    private var addressSheet: some View {
        VStack(spacing: Spacing.x3) {
            TextField("Search or enter address", text: $address)
                .textInputAutocapitalization(.never)
                .keyboardType(.webSearch)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .padding(Spacing.x3)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.control, style: .continuous))
                .onSubmit {
                    if let url = WebProfile.destination(for: address) { page.load(url) }
                    typing = false
                }
        }
        .padding(Spacing.x5)
    }
}
