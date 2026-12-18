import SwiftUI

/// The iPhone's Home: dadi's five pages in the system tab bar (liquid glass that shrinks while a page scrolls; an open thread hides it and owns its bottom), each in its own
/// navigation stack with a real navigation bar, its title and its toolbar; Agents is a split view. Talk to Dadi is the tab
/// bar's bottom accessory in portrait and a toolbar button in landscape, where a second bar would cost too much height.
struct PhoneHome: View {
    let online: Bool
    @Binding var page: HomeView.Page

    /// - Parameters:
    ///   - drafts: the thread drafts to start from; a scene passes some already typed.
    init(online: Bool, page: Binding<HomeView.Page>, drafts: ThreadDrafts = ThreadDrafts()) {
        (self.online, _page, _drafts) = (online, page, State(initialValue: drafts))
    }

    /// What the Agents tab shows: the list or a thread, kept while another tab is open.
    @State private var dadiPage: HomeView.Page = .dadi
    /// The agent whose sheet is up.
    @State private var agentSheet: String?
    /// The router dock: the draft, the composer over the page and the last send.
    @State private var router = RouterDock()
    /// Where the dock's socket and the keyboard are, which the one composer is placed from and a thread keeps clear of.
    @State private var stage = ComposerStage()
    /// Each thread's draft, which its composer writes.
    @State private var drafts: ThreadDrafts
    /// The dock's re-select of the tab already open.
    @State private var reselect = TabReselect()
    @Environment(\.landscape) private var wide

    @Environment(Push.self) private var push
    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(PlannerStore.self) private var plannerStore
    @Environment(UndoLedger.self) private var undo
    @Environment(FilesStore.self) private var fileStore
    @Environment(GharStore.self) private var ghar
    @Environment(ChaaviStore.self) private var chaavi
    /// True while Chaavi's new item sheet is up.
    @State private var creatingItem = false
    @Environment(SystemStore.self) private var system
    /// The System section the jump menu asked the page to scroll to.
    @State private var systemFocus: SystemPage.Section?
    /// The pages pushed on System's stack: the Browser.
    @State private var systemPath = NavigationPath()
    @Environment(WebStore.self) private var web

    var body: some View {
        dock
            .sheet(isPresented: Binding { agentSheet != nil } set: { if !$0 { agentSheet = nil } }) {
                if let agentId = agentSheet {
                    AgentSheet(agentId: agentId, selectAgent: { agentSheet = $0 }) { thread in
                        agentSheet = nil
                        show(.thread(thread))
                    }
                        .id(agentId)
                }
            }
            .sensoryFeedback(.pick, trigger: page.tab)
            .onChange(of: push.opening, initial: true) {
                guard let agentId = push.opening else { return }
                push.opening = nil
                show(.thread(agentId))
            }
            .onChange(of: page, initial: true) {
                if page.tab == .dadi { dadiPage = page }
            }
            .overlay { HomeComposer(stage: stage, router: router, thread: openThread, routing: threads.routing, online: online, sendToRouter: sendToRouter) }
            .sensoryFeedback(.done, trigger: router.handedOff)
            .environment(stage)
    }

    /// The five pages in the system tab bar.
    private var dock: some View {
        TabView(selection: tabSelection) {
            Tab(value: HomeView.Tab.dadi) {
                AgentsTab(page: $page, dadiPage: $dadiPage, drafts: drafts, wide: wide, online: online, show: show(_:), openDetails: { agentSheet = $0 }, talk: { router.compose() })
            } label: {
                Label("Agents", image: page.tab == .dadi ? "AgentMarkFill" : "AgentMark")
            }
            .badge(threads.unread)
            Tab("Planner", systemImage: "calendar", value: HomeView.Tab.planner) {
                NavigationStack {
                    PlannerPage(store: plannerStore, undo: undo, online: online, message: plannerMessage(_:ready:), reachable: agents.isActive, nameOf: threads.name(of:))
                        .fieldGround()
                        .toolbar { talkItem }
                }
            }
            Tab("Ghar", systemImage: "house", value: HomeView.Tab.ghar) {
                NavigationStack {
                    GharPage(store: ghar)
                        .fieldGround()
                        .toolbar { talkItem }
                }
            }
            Tab("Chaavi", systemImage: ChaaviTypeIcon.vault, value: HomeView.Tab.chaavi) {
                NavigationStack {
                    ChaaviPage(store: chaavi, creating: $creatingItem)
                        .fieldGround()
                        .toolbar { talkItem }
                }
            }
            Tab("System", systemImage: "server.rack", value: HomeView.Tab.system) {
                NavigationStack(path: $systemPath) {
                    SystemPage(store: system, focus: $systemFocus, nameOf: threads.name(of:), online: online,
                               openBrowser: { systemPath.append(WebRoute.browser) }, browserSummary: Self.browserSummary(web.tree))
                        .fieldGround()
                        .toolbar { talkItem }
                        .navigationDestination(for: WebRoute.self) { _ in
                            WebPage(store: web, online: online).fieldGround()
                        }
                }
            }
        }
        // A thread opens at its newest message and is read by scrolling up into its history, so there the dock tucks away on
        // the way up and comes back on the way down to the newest message and the composer; the tab roots read downwards. The
        // newest button's scroll (ThreadScroller) re-reads the end on every frame, so the dock moving mid-scroll only moves
        // where it lands.
        .tabBarMinimizeBehavior(page.isThread ? .onScrollUp : .onScrollDown)
        .tabViewBottomAccessory(isEnabled: !wide) {
            DockAccessory(stage: stage)
        }
        .tint(.sageDeep)
        .environment(reselect)
        .background { TabReselectProbe(reselected: reselected) }
    }

    /// Talk to Dadi in a page's bar while the tab bar's accessory is off (landscape).
    @ToolbarContentBuilder
    private var talkItem: some ToolbarContent {
        if wide {
            ToolbarItem(placement: .topBarLeading) {
                Button { router.compose() } label: { DadiMark(size: 26, active: threads.routing) }
                    .disabled(!online)
                    .accessibilityLabel("Talk to Dadi")
            }
        }
    }

    /// What the System page's Browser row says: how many tabs are pinned or favorite; nil before the tree is read.
    private static func browserSummary(_ tree: WebTree?) -> String? {
        guard let tree else { return nil }
        let own = Set(tree.spaces.map(\.id))
        let held = tree.tabs.filter { $0.pinned && own.contains($0.workspaceId) }
        return held.isEmpty ? "No pinned tabs" : "\(held.count) pinned"
    }

    /// The dock's re-select, the same for every tab: a page in a sub-state goes back to its root; one already at its
    /// root is left to scroll to the top. The Planner goes to today and scrolls to now, which its page does on the re-select.
    private func reselected(_ tab: HomeView.Tab) {
        guard tab == page.tab else { return }
        reselect.fire(tab)
        let inSubState: Bool
        switch tab {
        case .chaavi: inSubState = chaavi.kind != .all || chaavi.scope != nil
        case .system: inSubState = systemFocus != nil || !systemPath.isEmpty
        case .dadi, .planner, .ghar: inSubState = false
        }
        switch TabReselect.reset(tab: tab, page: page, inSubState: inSubState) {
        case .agentsList: show(.dadi)
        case .chaaviEverything:
            withAnimation(Motion.settle) { (chaavi.kind, chaavi.scope) = (.all, nil) }
        case .systemOverview: (systemFocus, systemPath) = (nil, NavigationPath())
        case .none: break
        }
    }

    /// Hands the composer's words to the router and, once it has sent them, opens the thread it chose when the Agents list is
    /// open; from any other page the page stays where it is. A failed send puts the draft back in the composer with a line
    /// saying why (RouterDock.sendError).
    private func sendToRouter() {
        router.send(threads: threads, files: fileStore) { messages in
            guard let first = messages.first, case .dadi = page else { return }
            show(.thread(first.toAgentId))
        }
    }

    /// The dock's selection: choosing Dadi goes back to the thread it had open.
    private var tabSelection: Binding<HomeView.Tab> {
        Binding {
            page.tab
        } set: { next in
            guard next != page.tab else { return }
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            page = next == .dadi ? dadiPage : next.home
        }
    }

    /// Opens the thread of the agent a Planner item belongs to, with Ankur's RSVP ready in its composer when given.
    private func plannerMessage(_ agentId: String, ready text: String?) {
        if let text { drafts.draft(for: agentId).text = text }
        show(.thread(agentId))
    }

    /// The open thread as the composer serves it: its agent, name and draft; nil on a tab root.
    private var openThread: (id: String, name: String, draft: ThreadDraft)? {
        guard case .thread(let agentId) = page else { return nil }
        return (agentId, threads.name(of: agentId), drafts.draft(for: agentId))
    }

    /// How long a tap on an agent waits for its messages before the thread opens and finishes loading itself.
    static let threadOpenWait = 1.0

    /// Opens `next`, in its own tab; a thread whose messages are not held yet is read first, so it never slides in empty.
    private func show(_ next: HomeView.Page) {
        let animation = dadiPage.swapsThread(for: next) ? nil : Motion.settle
        if case .thread(let agentId) = next, threads.history[agentId] == nil { Task { await threads.preloadThread(agentId: agentId, upTo: Self.threadOpenWait); withAnimation(animation) { (dadiPage, page) = (next, next) } }; return }
        withAnimation(animation) {
            if next.tab == .dadi { dadiPage = next }
            page = next
        }
    }
}

/// A page pushed on System's stack.
enum WebRoute: Hashable {
    /// The Browser page.
    case browser
}
