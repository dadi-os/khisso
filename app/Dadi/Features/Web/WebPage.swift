import SwiftUI

/// The Browser page, pushed from System: Ankur's spaces and their tabs, and the agents' live tabs. A glass menu in the bar
/// chooses the space (his own first, then the agents' workspaces that hold a tab); the page shows the favorites across every
/// space as a row of icons, then the space's pinned tabs, then its open ones, each saying when it goes. Loading, an empty
/// space, a failed read and an out-of-date tree each have their own state.
struct WebPage: View {
    let store: WebStore
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool

    @State private var copies = 0
    /// The pointer open in the browser screen.
    @State private var opened: WebTab?
    /// The agent's tab watched live.
    @State private var watching: WebTab?
    /// True while the new tab sheet is up.
    @State private var adding = false
    @State private var typed = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                if let tree = store.tree, let space = store.space {
                    stale
                    if let problem = store.writeProblem { Text(problem).font(.footnote).foregroundStyle(Color.inkMuted).onTapGesture { store.writeProblem = nil } }
                    content(tree, space)
                } else if store.problem == nil {
                    SkeletonRows(count: 5, height: 56)
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x2)
            .padding(.bottom, Spacing.x8)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
            .animation(Motion.settle, value: store.tree)
        }
        .overlay {
            if let problem = store.problem, store.tree == nil {
                ErrorCard(service: "nas", status: store.problemStatus, message: Self.words(problem, status: store.problemStatus)) { Task { await store.load() } }
            }
        }
        .refreshable { await store.load() }
        .pinnedLeadingTitle("Browser")
        .toolbar {
            if let tree = store.tree, let space = store.space {
                if !space.isAgent {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("New tab", systemImage: "plus") { typed = ""; adding = true }.buttonStyle(.glass)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { spaceMenu(tree, current: space) }
            }
        }
        .task { await store.load() }
        .navigationDestination(item: $opened) { tab in
            WebBrowser(store: store, tab: tab, space: tab.workspaceId).fieldGround()
        }
        .navigationDestination(item: $watching) { tab in
            WebAgentTab(store: store, tabId: tab.id).fieldGround()
        }
        .sheet(isPresented: $adding) { newTab.presentationDetents([.height(160)]) }
        .sensoryFeedback(.done, trigger: copies)
    }

    /// The new tab sheet: an address or a search, then the page opens in this space.
    private var newTab: some View {
        TextField("Search or enter address", text: $typed)
            .textInputAutocapitalization(.never)
            .keyboardType(.webSearch)
            .autocorrectionDisabled()
            .submitLabel(.go)
            .padding(Spacing.x3)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.control, style: .continuous))
            .padding(Spacing.x5)
            .onSubmit {
                guard let space = store.space, let url = WebProfile.destination(for: typed) else { return }
                adding = false
                Task { opened = await store.createTab(in: space, address: url) }
            }
    }

    /// The reason a read failed, said plainly: the browser on the box not running is its own state.
    static func words(_ message: String, status: Int?) -> String {
        status == 503 ? "The browser on the box is not running." : message
    }

    @ViewBuilder
    private var stale: some View {
        if let problem = store.problem, let since = store.lastRead {
            if online { ModuleBanner(module: "nas", why: Self.words(problem, status: store.problemStatus)) } else { StaleBanner(since: since) }
        }
    }

    @ViewBuilder
    private func content(_ tree: WebTree, _ space: WebWorkspace) -> some View {
        let favorites = tree.favoriteTabs
        let pinned = tree.pinned(in: space.id)
        let open = tree.open(in: space.id)
        if favorites.isEmpty && pinned.isEmpty && open.isEmpty {
            ContentUnavailableView {
                Label(space.isAgent ? "Nothing open" : "No tabs", systemImage: "globe")
            } description: {
                Text(space.isAgent ? "Its tabs show here while it browses." : "Pin a tab in Thaali, or open one here.")
            }
            .padding(.top, Spacing.x8)
        }
        if !favorites.isEmpty { favoriteRow(favorites) }
        ListedSection(title: "Pinned", items: pinned, summary: "\(pinned.count)") { tabs in rows(tabs) }
        ListedSection(title: space.isAgent ? "Tabs" : "Open", items: open, summary: "\(open.count)") { tabs in rows(tabs) }
    }

    /// Every favorite across the spaces as icons on the field.
    private func favoriteRow(_ tabs: [WebTab]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Favorites", count: "\(tabs.count)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.x4) {
                    ForEach(tabs) { tab in
                        HoldCell(action: { opened = tab }, corner: Radius.control, menu: menu(for: tab)) {
                            VStack(spacing: Spacing.x1) {
                                WebFavicon(name: tab.heading, size: 52) { await store.icon(of: tab) }
                                Text(tab.domain ?? tab.heading).font(.caption2).foregroundStyle(Color.inkMuted).lineLimit(1).frame(width: 64)
                            }
                            .padding(Spacing.x1)
                        }
                        .accessibilityLabel(tab.heading)
                    }
                }
            }
        }
    }

    /// `tabs` as rows of one flush card with a hairline between each.
    private func rows(_ tabs: [WebTab]) -> some View {
        PopoverCard(flush: true) {
            VStack(spacing: 0) {
                ForEach(tabs) { tab in
                    HoldCell(action: { if tab.place == .local { opened = tab } else { watching = tab } }, corner: Radius.control, menu: menu(for: tab)) {
                        WebTabRow(tab: tab) { await store.icon(of: tab) }
                    }
                    if tab.id != tabs.last?.id { Hairline().padding(.horizontal, Spacing.x4) }
                }
            }
        }
    }

    /// The hold menu of a tab: its address.
    private func menu(for tab: WebTab) -> [[HoldItem]] {
        [tab.url.map { address in [HoldItem(title: "Copy address", symbol: "link") { UIPasteboard.general.string = address; copies += 1 }] } ?? []]
    }

    /// The space menu: Ankur's spaces, then the agents' live workspaces.
    private func spaceMenu(_ tree: WebTree, current: WebWorkspace) -> some View {
        GlassMenu(title: "Space", symbol: "square.stack", active: tree.spaces.count + tree.agentSpaces.count > 1 ? current.name : nil) {
            Section {
                ForEach(tree.spaces) { space in choice(space, current: current) }
            }
            if !tree.agentSpaces.isEmpty {
                Section("Agents") {
                    ForEach(tree.agentSpaces) { space in choice(space, current: current) }
                }
            }
        }
    }

    private func choice(_ space: WebWorkspace, current: WebWorkspace) -> some View {
        Button { store.choose(space) } label: {
            if space.id == current.id { Label(space.name, systemImage: "checkmark") } else { Text(space.name) }
        }
    }
}
