import SwiftUI
import UIKit

/// A tab's page filling the popover edge to edge, under the grabber and the home indicator (the web view's own content keeps
/// to the safe areas), with one footer island floating over its foot: the tabs button, the address pill and the menu in a single
/// glass capsule, the load running along its bottom edge. The page's content is inset by the island's height, so nothing hides
/// under it, and the island rides above the keyboard. A pointer that is not loaded fills the popover with its title and a Load
/// page button, since a pointer loads only when tapped. An agent's tab is the live stream. A tab that shows nothing yet,
/// a blank page or a new tab made on the desk, shows the blank-tab page, where it becomes a page, a file tab or a terminal.
///
/// Gestures: a swipe down from the grabber, or from the top edge of the page while its scroll is at the top, is the system
/// sheet's and dismisses the popover; it never competes with the page's own scrolling, which wins anywhere else. A swipe down
/// on the island dismisses it too; a swipe left or right on the island moves along the tabs (for a pane of a composed tab,
/// along its panes, and the island carries the layout key, which jumps to one); the system edge swipes stay the
/// page's back and forward. Moving to another tab swaps the page at once: the one left is never shown fading under the one
/// arriving. A tap off the address field, on the page or the island, closes the field without navigating.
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
    /// The composed tab this page is a pane of; nil for a tab with a row of its own.
    private var composed: WebComposed? { store.composed(holding: tab) }

    /// Whether the blank-tab page shows: an own tab with no address, until a page has really started in it.
    private var blank: Bool {
        if current.isNew { return true }
        guard tab.place == .local, current.isBlank else { return false }
        return WebTab.isBlankAddress(page?.state.url?.absoluteString)
    }

    var body: some View {
        ZStack {
            content
                .dadiAnimation(Motion.fast, value: page == nil)
                .transaction(value: tab.id) { $0.animation = nil }
            if editor.isEditing && !blank {
                Color.black.opacity(0.001).ignoresSafeArea().onTapGesture(perform: stopEditing)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: tab.id) { if blank, !editor.isEditing { editor.begin(with: "") } }
        .overlay(alignment: .bottom) { foot }
        .confirmationDialog("Fill with", isPresented: Binding { !choosing.isEmpty } set: { if !$0 { choosing = [] } }, titleVisibility: .visible) {
            ForEach(choosing) { item in
                Button([item.name, item.login?.username].compactMap { $0 }.joined(separator: ", ")) { fill(item) }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if blank {
            WebBlankTab(store: store, content: store.tree?.blankPage(in: tab.workspaceId, excluding: tab.id) ?? WebBlankPage(pinned: [], recent: []),
                        query: editor.isEditing ? editor.text : "", tabs: store.opens(in: area).filter { $0.id != tab.id }, open: go, show: show, turn: turn)
                .padding(.bottom, footHeight)
                .transition(.opacity)
        } else if tab.place == .box {
            WebAgentTab(store: store, tabId: tab.id).id(tab.id)
                .padding(.top, Spacing.x6)
                .padding(.bottom, footHeight)
        } else if let page {
            WebPageView(controller: page, bottomInset: footHeight).id(tab.id)
                .ignoresSafeArea()
                .overlay { WebPageFailure(page: page, footHeight: footHeight) }
        } else {
            VStack(spacing: Spacing.x3) {
                WebFavicon(name: tab.name, size: 52, loaded: false) { await store.icon(of: tab) }
                Text(tab.name).font(.headline).multilineTextAlignment(.center).lineLimit(2)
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

    // MARK: Foot

    private var foot: some View {
        VStack(spacing: Spacing.x2) {
            fillPill
            if composed == nil { WebTabStrip(store: store, area: area, current: tab.id, show: show) }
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
            if let composed { WebPaneKey(composed: composed, current: tab.id, size: Self.islandHeight - Spacing.x2, show: show) }
            if tab.place == .local { menu }
        }
        .padding(.horizontal, Spacing.x1)
        .frame(height: Self.islandHeight)
        .background { Color.clear.contentShape(.capsule).onTapGesture(perform: stopEditing) }
        .glassEffect(.regular, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.rule, lineWidth: 0.5) }
        .overlay { WebLoadLine(page: page) }
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
        .simultaneousGesture(DragGesture(minimumDistance: WebBarSwipe.reach / 2).onEnded { swipe(WebBarSwipe.read($0.translation)) })
    }

    private func swipe(_ swipe: WebBarSwipe?) {
        guard let swipe else { return }
        switch swipe {
        case .dismiss: dismiss()
        case .next: if let next = neighbour(1) { show(next) }
        case .previous: if let previous = neighbour(-1) { show(previous) }
        }
    }

    /// The tab `step` places along: the next pane of its composed tab, or the next tab of the workspace's strip.
    private func neighbour(_ step: Int) -> WebTab? {
        if let composed { return composed.neighbour(of: tab.id, step: step) }
        return store.tree?.neighbour(of: tab.id, step: step, in: area)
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
                    if let typed = editor.commit(), let url = WebProfile.destination(for: typed) { navigate(to: url) }
                    focused = false
                }
        } else {
            Button {
                guard tab.place == .local || blank else { return }
                editor.begin(with: blank ? "" : page?.state.url?.absoluteString ?? tab.url ?? "")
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
            .disabled(tab.place == .local && page == nil && !blank)
            .accessibilityLabel("Address")
            .accessibilityValue(host)
        }
    }

    /// Opens `url` in this tab, lighting its page first when the tab has none yet.
    private func navigate(to url: URL) {
        Task {
            if current.isNew {
                if let made = await store.turn(current, intoPageAt: url) { _ = await store.light(made) }
            } else {
                await store.light(tab).load(url)
            }
        }
    }

    /// Makes this tab, which shows nothing, a file tab at `path`, or a terminal for nil, and shows what comes of it.
    private func turn(_ path: String?) {
        stopEditing()
        Task { if let made = await store.turn(current, intoFileAt: path) { show(made) } }
    }

    /// A quick link on the blank page: its page opens here, in this tab.
    private func go(_ link: WebTab) {
        editor.cancel()
        focused = false
        guard let address = link.url, let url = URL(string: address) else { return }
        navigate(to: url)
    }

    /// A tap off the address field: the field closes, nothing typed is kept, the keyboard goes.
    private func stopEditing() {
        guard editor.isEditing else { return }
        editor.cancel()
        focused = false
    }

    private var host: String {
        blank ? "a blank tab" : tab.place == .box ? (tab.domain ?? tab.name) : (page?.state.url?.host() ?? tab.domain ?? "New tab")
    }

    private var menu: some View {
        WebPageMenu(store: store, tab: current, pane: composed != nil, finish: finish, size: Self.islandHeight - Spacing.x2)
    }

    /// Unloads the loaded page (the tab stays as a pointer), or deletes the unloaded pointer and shows the next tab of the strip,
    /// else the one before, else the list.
    private func finish(_ end: WebTabEnd) {
        if end == .unload {
            store.unload(current)
            return
        }
        let successor = store.tree?.successor(closing: tab.id, in: area)
        store.delete(current)
        if let successor { show(successor) } else { list() }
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
            .transition(.drift(edge: .bottom))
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
