import SwiftUI

/// The iPhone's Home: dadi's five pages in the system tab bar (liquid glass that shrinks while a page scrolls; an open thread hides it and owns its bottom), each in its own
/// navigation stack with a real navigation bar, its title and its toolbar; Agents is a split view. Talk to Dadi is the tab
/// bar's bottom accessory in portrait and a toolbar button in landscape, where a second bar would cost too much height.
struct PhoneHome: View {
    /// The toasts over the page.
    let toaster: Toaster
    let online: Bool
    @Binding var page: HomeView.Page

    /// - Parameters:
    ///   - drafts: the thread drafts to start from; a scene passes some already typed.
    ///   - route: where the Planner starts; a scene passes the Week or the Month.
    init(toaster: Toaster, online: Bool, page: Binding<HomeView.Page>, drafts: ThreadDrafts = ThreadDrafts(), route: PlannerRoute? = nil) {
        (self.toaster, self.online, _page, _drafts, _planner) = (toaster, online, page, State(initialValue: drafts), State(initialValue: route ?? PlannerRoute(remembered: UserDefaults.standard.string(forKey: Self.plannerViewKey))))
    }

    /// Where the Planner's last view is kept, so it opens where Ankur left it.
    static let plannerViewKey = "plannerView"

    /// What the Agents tab shows: the list or a thread, kept while another tab is open.
    @State private var dadiPage: HomeView.Page = .dadi
    /// The agent whose sheet is up.
    @State private var agentSheet: String?
    /// The router dock: the draft, the composer over the page and the last send.
    @State private var router = RouterDock()
    /// The dock bar's frame and whether a composer is out of it, shared by the bar and both composers.
    @State private var dockStage = DockStage()
    /// Each thread's draft, which its composer writes.
    @State private var drafts: ThreadDrafts
    /// The dock's re-select of the tab already open.
    @State private var reselect = TabReselect()
    @Environment(\.landscape) private var wide

    /// What the Planner shows, set from its title menu, Week and Month, and a re-tap of its tab.
    @State private var planner: PlannerRoute
    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(PlannerStore.self) private var plannerStore
    @Environment(FilesStore.self) private var fileStore
    @Environment(GharStore.self) private var ghar
    /// What the Ghar page is narrowed to, set from its glass menu and remembered between launches.
    @AppStorage("ghar.scope") private var gharFilter = GharPage.Filter.everywhere
    @Environment(ChaaviStore.self) private var chaavi
    /// True while Chaavi's new item sheet is up.
    @State private var creatingItem = false
    @Environment(SystemStore.self) private var system
    /// The System section the jump menu asked the page to scroll to.
    @State private var systemFocus: SystemPage.Section?

    var body: some View {
        dock
            .sheet(isPresented: Binding { agentSheet != nil } set: { if !$0 { agentSheet = nil } }) {
                if let agentId = agentSheet {
                    AgentSheet(agentId: agentId, selectAgent: { agentSheet = $0 }) {
                        agentSheet = nil
                        show(.thread(agentId))
                    }
                        .id(agentId)
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                }
            }
            .sensoryFeedback(.pick, trigger: page.tab)
            .onChange(of: page, initial: true) {
                if page.tab == .dadi { dadiPage = page }
            }
            .overlay { RouterCompose(dock: router, active: threads.routing, send: sendToRouter) }
            .toasts(toaster, inset: Spacing.x2)
            .sensoryFeedback(.done, trigger: router.handedOff)
            .onChange(of: planner.view) { _, view in UserDefaults.standard.set(view.rawValue, forKey: Self.plannerViewKey) }
            .homeToasts(toaster, routerSending: router.sending, openAgent: { agentSheet = $0 })
            .environment(dockStage)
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
                    PlannerPage(store: plannerStore, route: $planner, online: online, message: plannerMessage(_:ready:), reachable: agents.isActive, nameOf: threads.name(of:))
                        .fieldGround()
                        .toolbar { talkItem }
                }
            }
            Tab("Ghar", systemImage: "house", value: HomeView.Tab.ghar) {
                NavigationStack {
                    GharPage(store: ghar, filter: $gharFilter)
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
                NavigationStack {
                    SystemPage(store: system, focus: $systemFocus, nameOf: threads.name(of:), online: online)
                        .fieldGround()
                        .toolbar { talkItem }
                }
            }
        }
        // A thread opens at its newest message and is read by scrolling up into its history, so there the dock tucks away on
        // the way up and comes back on the way down to the newest message and the composer; the tab roots read downwards. The
        // newest button's scroll (ThreadScroller) re-reads the end on every frame, so the dock moving mid-scroll only moves
        // where it lands.
        .tabBarMinimizeBehavior(page.isThread ? .onScrollUp : .onScrollDown)
        .tabViewBottomAccessory(isEnabled: !wide) {
            DockAccessory(router: router, active: threads.routing, online: online, thread: openThread, stage: dockStage)
                .denseDynamicType()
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

    /// The dock's re-select, the same for every tab: a page in a sub-state goes back to its root; one already at its
    /// root is left to scroll to the top. The Planner goes back to Timeline on today, and scrolls to now when it is there.
    private func reselected(_ tab: HomeView.Tab) {
        guard tab == page.tab else { return }
        reselect.fire(tab)
        let inSubState: Bool
        switch tab {
        case .chaavi: inSubState = chaavi.kind != .all || chaavi.scope != nil
        case .ghar: inSubState = gharFilter != .everywhere
        case .system: inSubState = systemFocus != nil
        case .dadi, .planner: inSubState = false
        }
        switch TabReselect.reset(tab: tab, page: page, inSubState: inSubState) {
        case .agentsList: show(.dadi)
        case .chaaviEverything:
            withAnimation(Motion.settle) { (chaavi.kind, chaavi.scope) = (.all, nil) }
        case .gharEverywhere: withAnimation(Motion.settle) { gharFilter = .everywhere }
        case .systemOverview: systemFocus = nil
        case .none: break
        }
    }

    /// Hands the composer's words to the router and, once it has sent them, opens the thread it chose when the Agents list is
    /// open; from any other page it toasts where they went instead (tap opens the thread), so the page is never taken away. A
    /// failed run keeps the draft, copies it to the clipboard and toasts the
    /// router's own words; tapping the toast reopens the composer.
    private func sendToRouter() {
        router.send(threads: threads, files: fileStore) { messages in
            guard let first = messages.first else { return }
            let agent = first.toAgentId
            if case .dadi = page { return show(.thread(agent)) }
            toaster.show(Toast(key: "routed", title: "Sent to \(threads.name(of: agent))", detail: first.content, symbol: "checkmark.circle.fill") { show(.thread(agent)) })
        } failed: { message in
            UIPasteboard.general.string = router.draft
            toaster.show(Toast(key: "router-send-failed", title: "Not sent, copied to your clipboard", detail: message, symbol: "exclamationmark.triangle.fill", failure: true) { router.compose() })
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

    /// Opens `next`, in its own tab; a thread whose messages are not held yet is read first, so it never slides in empty.
    /// The open thread as the dock shows it: its agent, name and draft; nil on a tab root.
    private var openThread: (id: String, name: String, draft: ThreadDraft)? {
        guard case .thread(let agentId) = page else { return nil }
        return (agentId, threads.name(of: agentId), drafts.draft(for: agentId))
    }

    private func show(_ next: HomeView.Page) {
        if case .thread(let agentId) = next, threads.history[agentId] == nil { Task { await threads.preloadThread(agentId: agentId); withAnimation(Motion.settle) { (dadiPage, page) = (next, next) } }; return }
        withAnimation(Motion.settle) {
            if next.tab == .dadi { dadiPage = next }
            page = next
        }
    }
}
