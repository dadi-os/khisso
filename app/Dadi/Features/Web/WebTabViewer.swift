import SwiftUI
import UIKit

/// What a swipe on the viewer's island means: left or right moves along the workspace's tabs, down dismisses the popover back
/// to the screen under it. Reading it is separate from drawing it so the choice of axis and distance is tested.
enum WebBarSwipe: Equatable {
    case next, previous, dismiss

    /// The least distance, in points, a drag travels to count as a swipe.
    static let reach: CGFloat = 40

    /// The swipe a drag of `translation` makes; nil while it is too short, or an upward drag.
    static func read(_ translation: CGSize) -> WebBarSwipe? {
        let across = abs(translation.width), down = translation.height
        if abs(down) > across { return down >= reach ? .dismiss : nil }
        guard across >= reach else { return nil }
        return translation.width < 0 ? .next : .previous
    }
}

/// A tab's page filling the popover edge to edge, under the grabber and the home indicator (the web view's own content keeps
/// to the safe areas), with one footer island floating over its foot: the tabs button, the address pill and the menu in a single
/// glass capsule, the load running along its bottom edge. The page's content is inset by the island's height, so nothing hides
/// under it, and the island rides above the keyboard. A pointer that is not loaded fills the popover with its title and a Load
/// page button, since a pointer loads only when tapped. An agent's tab is the live stream.
///
/// Gestures: a swipe down from the grabber, or from the top edge of the page while its scroll is at the top, is the system
/// sheet's and dismisses the popover; it never competes with the page's own scrolling, which wins anywhere else. A swipe down
/// on the island dismisses it too; a swipe left or right on the island moves along the tabs; the system edge swipes stay the
/// page's back and forward. A tap off the address field, on the page or the island, closes the field without navigating.
struct WebTabViewer: View {
    let store: WebStore
    let area: WebArea
    let tab: WebTab
    /// Moves to another tab of the strip without loading it.
    let show: (WebTab) -> Void
    /// Returns to the list of tabs.
    let list: () -> Void

    /// The island's height.
    static let islandHeight: CGFloat = 52

    @State private var editor = WebAddressEditor()
    @State private var choosing: [ChaaviItem] = []
    @State private var fillProblem: String?
    /// The height of everything floating at the foot (the fill pill, the tab strip and the island), which the page keeps clear.
    @State private var footHeight: CGFloat = 0
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    private var page: WebPageController? { store.pages[tab.id] }
    private var current: WebTab { store.current(tab) }

    var body: some View {
        ZStack {
            content
            if editor.isEditing {
                Color.black.opacity(0.001).ignoresSafeArea().onTapGesture(perform: stopEditing)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) { foot }
        .confirmationDialog("Fill with", isPresented: Binding { !choosing.isEmpty } set: { if !$0 { choosing = [] } }, titleVisibility: .visible) {
            ForEach(choosing) { item in
                Button([item.name, item.login?.username].compactMap { $0 }.joined(separator: ", ")) { fill(item) }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if tab.place == .box {
            WebAgentTab(store: store, tabId: tab.id).id(tab.id)
                .padding(.top, Spacing.x6)
                .padding(.bottom, footHeight)
        } else if let page {
            WebPageView(controller: page, bottomInset: footHeight).id(tab.id)
                .ignoresSafeArea()
                .overlay { failure(page) }
        } else {
            VStack(spacing: Spacing.x3) {
                WebFavicon(name: tab.heading, size: 52, loaded: false) { await store.icon(of: tab) }
                Text(tab.heading).font(.headline).multilineTextAlignment(.center).lineLimit(2)
                if let host = tab.domain { Text(host).font(.subtext).foregroundStyle(Color.inkMuted) }
                Button { Task { _ = await store.light(tab) } } label: { Label("Load page", systemImage: "arrow.down.circle").fontWeight(.semibold).foregroundStyle(Color.ink) }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .accessibilityIdentifier("web-load")
            }
            .padding(Spacing.x6)
            .padding(.bottom, footHeight)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func failure(_ page: WebPageController) -> some View {
        Group {
            if let words = page.failure {
                ContentUnavailableView {
                    Label("This page didn't load", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(words)
                } actions: {
                    Button("Reload") { page.reload() }.buttonStyle(.glass)
                }
                .padding(.bottom, footHeight)
                .background(.background)
            }
        }
    }

    // MARK: Foot

    private var foot: some View {
        VStack(spacing: Spacing.x2) {
            fillPill
            WebTabStrip(store: store, area: area, current: tab.id, show: show)
            island
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footHeight = $0 }
    }

    /// The one glass capsule: the tabs button, the address pill and the menu, 8 pt apart, one outline, one shadow, the load along
    /// its bottom edge.
    private var island: some View {
        HStack(spacing: Spacing.x2) {
            Button(action: list) {
                Label("\(store.tabs(in: area).count)", systemImage: "square.on.square").fontWeight(.semibold).foregroundStyle(Color.ink)
                    .padding(.horizontal, Spacing.x3)
                    .frame(height: Self.islandHeight - Spacing.x2)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tabs")
            .accessibilityIdentifier("web-tabs")
            pill
            if tab.place == .local { menu }
        }
        .padding(.horizontal, Spacing.x1)
        .frame(height: Self.islandHeight)
        .background { Color.clear.contentShape(.capsule).onTapGesture(perform: stopEditing) }
        .glassEffect(.regular, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.rule, lineWidth: 0.5) }
        .overlay { progress }
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
        .simultaneousGesture(DragGesture(minimumDistance: WebBarSwipe.reach / 2).onEnded { swipe(WebBarSwipe.read($0.translation)) })
    }

    /// The load, a thin line along the island's bottom edge, cut to its capsule.
    @ViewBuilder
    private var progress: some View {
        if let page, page.state.loading {
            GeometryReader { box in
                Rectangle().fill(Color.sageDeep).frame(width: box.size.width * page.progress, height: 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            .clipShape(.capsule)
            .allowsHitTesting(false)
        }
    }

    private func swipe(_ swipe: WebBarSwipe?) {
        guard let swipe else { return }
        switch swipe {
        case .dismiss: dismiss()
        case .next: if let next = store.tree?.neighbour(of: tab.id, step: 1, in: area) { show(next) }
        case .previous: if let previous = store.tree?.neighbour(of: tab.id, step: -1, in: area) { show(previous) }
        }
    }

    @ViewBuilder
    private var pill: some View {
        let height = Self.islandHeight - Spacing.x2
        if editor.isEditing {
            TextField("Search or enter address", text: $editor.text)
                .focused($focused)
                .textInputAutocapitalization(.never)
                .keyboardType(.webSearch)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .padding(.horizontal, Spacing.x4)
                .frame(height: height)
                .background(.quaternary.opacity(0.4), in: .capsule)
                .onAppear { focused = true }
                .onChange(of: focused) { _, focusedNow in if !focusedNow { editor.cancel() } }
                .onSubmit {
                    if let typed = editor.commit(), let url = WebProfile.destination(for: typed) { page?.load(url) }
                    focused = false
                }
        } else {
            Button {
                guard tab.place == .local else { return }
                editor.begin(with: page?.state.url?.absoluteString ?? tab.url ?? "")
            } label: {
                HStack(spacing: Spacing.x1) {
                    if (page?.state.url ?? tab.url.flatMap(URL.init(string:)))?.scheme == "https" { Image(systemName: "lock.fill").font(.caption2) }
                    Text(host).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(.quaternary.opacity(0.4), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .disabled(tab.place == .local && page == nil)
            .accessibilityLabel("Address")
            .accessibilityValue(host)
        }
    }

    /// A tap off the address field: the field closes, nothing typed is kept, the keyboard goes.
    private func stopEditing() {
        guard editor.isEditing else { return }
        editor.cancel()
        focused = false
    }

    private var host: String {
        tab.place == .box ? (tab.domain ?? tab.heading) : (page?.state.url?.host() ?? tab.domain ?? "New tab")
    }

    private var menu: some View {
        Menu {
            if let page {
                Button(page.state.loading ? "Stop" : "Reload", systemImage: page.state.loading ? "xmark" : "arrow.clockwise") { page.state.loading ? page.stop() : page.reload() }
                Button("Back", systemImage: "chevron.backward") { page.goBack() }.disabled(!page.state.canGoBack)
                Button("Forward", systemImage: "chevron.forward") { page.goForward() }.disabled(!page.state.canGoForward)
                Divider()
            }
            if let url = page?.state.url ?? tab.url.flatMap(URL.init(string:)) {
                Button("Copy address", systemImage: "link") { UIPasteboard.general.string = url.absoluteString }
                ShareLink(item: url)
                Divider()
            }
            Button(current.pinned ? "Unpin" : "Pin", systemImage: current.pinned ? "pin.slash" : "pin") { Task { await store.setPinned(current, !current.pinned) } }
            let end = WebTabEnd(loaded: store.isLoaded(current))
            Button(end.title, systemImage: end.symbol, role: end == .delete ? .destructive : nil) { finish(end) }
        } label: {
            Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                .frame(width: Self.islandHeight - Spacing.x2, height: Self.islandHeight - Spacing.x2)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page menu")
        .accessibilityIdentifier("Page menu")
    }

    /// Closes the loaded page (the tab stays as a pointer), or deletes the unloaded pointer and shows the next tab of the strip,
    /// else the one before, else the list.
    private func finish(_ end: WebTabEnd) {
        if end == .close {
            withAnimation(Motion.settle) { store.close(current) }
            return
        }
        let successor = store.tree?.successor(closing: tab.id, in: area)
        Task {
            guard await store.delete(current) else { return }
            if let successor { show(successor) } else { list() }
        }
    }

    // MARK: Fill

    /// The fill pill, shown only while a password, username or code field has focus: it asks Face ID, then fills from the
    /// vault's login for this site (a choice when several fit). It never submits.
    @ViewBuilder
    private var fillPill: some View {
        if let page, let field = page.field {
            VStack(spacing: Spacing.x1) {
                if let fillProblem { ProblemLabel(fillProblem) }
                Button { startFill(field) } label: {
                    Label(field.kind == .code ? "Fill code" : "Fill with dadi", systemImage: field.kind == .code ? "number" : "key.fill").fontWeight(.semibold).foregroundStyle(Color.ink)
                        .padding(.horizontal, Spacing.x3)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("web-fill")
            }
        }
    }

    private func startFill(_ field: WebField) {
        Task {
            do {
                let fits = try await store.logins(for: field)
                fillProblem = fits.isEmpty ? "Nothing saved for \(field.host)." : nil
                if fits.count == 1, let only = fits.first { fill(only) } else { choosing = fits }
            } catch {
                fillProblem = error.localizedDescription
            }
        }
    }

    private func fill(_ item: ChaaviItem) {
        guard let page, let field = page.field else { return }
        Task {
            do {
                try await page.fill(try await store.values(of: item, for: field))
                fillProblem = nil
            } catch {
                fillProblem = "Couldn't fill: \(error.localizedDescription)"
            }
        }
    }
}
