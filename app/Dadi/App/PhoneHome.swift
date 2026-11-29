import SwiftUI

/// The iPhone's Home: dadi's five pages in the system tab bar (liquid glass that shrinks while a page scrolls), with the drawer
/// lying underneath. A swipe from the left edge or the menu button slides the whole page, dock and all, to uncover the drawer,
/// following the finger and springing open or closed by where and how fast it was let go; a swipe left or a tap on the page closes
/// it. Pages run the full height of the screen, their content scrolling up under the floating bar and down under the dock.
struct PhoneHome: View {
    /// The toasts over the page.
    let toaster: Toaster
    let online: Bool
    @Binding var page: HomeView.Page

    /// - Parameter drafts: the thread drafts to start from; a scene passes some already typed.
    init(toaster: Toaster, online: Bool, page: Binding<HomeView.Page>, drafts: ThreadDrafts = ThreadDrafts()) {
        (self.toaster, self.online, _page, _drafts) = (toaster, online, page, State(initialValue: drafts))
    }

    @State private var open = false
    @State private var drag: CGFloat = 0
    @State private var opened = 0
    /// What the Agents tab shows: the list or a thread, kept while another tab is open.
    @State private var dadiPage: HomeView.Page = .dadi
    /// What the drawer narrowed the agent list to.
    @State private var agentsFilter = AgentGroups.Filter.all
    /// False until Home has settled in from Connecting, so the bar fades in
    /// after Connecting rather than arriving with it.
    @State private var arrived = false
    /// True while a sideways drag is moving the drawer and just after, so the
    /// row a swipe ends on is not taken as a tap.
    @State private var swiping = false
    /// The agent whose sheet is up.
    @State private var agentSheet: String?
    /// The router dock: the draft, the composer over the page and the last send.
    @State private var router = RouterDock()
    /// Each thread's draft, which the dock's accessory writes while its thread is open.
    @State private var drafts: ThreadDrafts
    /// The period the Planner shows, printed in its top bar.
    @State private var plannerLabel = ""
    /// The dock's re-select of the tab already open.
    @State private var reselect = TabReselect()
    @Namespace private var sheetWordmark
    @Environment(\.verticalSizeClass) private var vertical

    /// True while the Planner is turned to landscape, where it shows the Week over the whole screen: no dock, a slim top bar.
    private var wide: Bool { page.tab == .planner && vertical == .compact }
    /// What the Planner shows, set from its name bubble, its drawer, Week and Month, and a re-tap of its tab.
    @State private var planner = PlannerRoute()
    /// Bumped to bring the Planner's Day view to now.
    @State private var plannerScrollNow = 0
    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(PlannerStore.self) private var plannerStore
    @Environment(FilesStore.self) private var fileStore
    /// Ghar's devices and tags, which its page and its drawer share.
    @Environment(GharStore.self) private var ghar
    /// What the Ghar page is narrowed to, set from its chips or its drawer.
    @State private var gharFilter = GharPage.Filter.everywhere
    /// Chaavi's vault, which its page and its drawer share.
    @Environment(ChaaviStore.self) private var chaavi
    /// True while Chaavi's new item sheet is up.
    @State private var creatingItem = false
    /// The box's status, devices and errors, which System's page and drawer share.
    @Environment(SystemStore.self) private var system
    /// The System section the drawer asked the page to scroll to.
    @State private var systemFocus: SystemPage.Section?

    /// The strip along the left edge that opens the drawer. It sits over the page, so a swipe that starts in it always pulls
    /// the drawer instead of moving the page, as the Planner's day swipe would.
    private let edge: CGFloat = 36

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width * 0.84, 340)
            let shift = max(0, min(width, (open ? width : 0) + drag))
            let progress = shift / width
            ZStack(alignment: .leading) {
                FieldBloom()
                Drawer {
                    HomeDrawerContent(tab: page.tab, planner: $planner, gharFilter: $gharFilter, agentsFilter: $agentsFilter, systemFocus: $systemFocus, online: online, swiping: swiping, close: { set(open: false) }, openThread: { show(.thread($0)) }, details: { agentSheet = $0 }, showAgents: { show(.dadi) }, message: plannerMessage(_:ready:))
                }
                    .frame(width: width)
                    .opacity(progress > 0 ? 1 : 0)
                dock
                    .overlay {
                        Color.black.opacity(0.18 * progress)
                            .ignoresSafeArea()
                            .allowsHitTesting(open)
                            .onTapGesture { set(open: false) }
                    }
                    .overlay(alignment: .leading) {
                        if !open && !page.isThread {
                            Color.clear
                                .frame(width: edge)
                                .contentShape(.rect)
                                .ignoresSafeArea()
                                .gesture(drawerDrag(width: width))
                        }
                    }
                    .clipShape(.rect(cornerRadius: 44 * min(1, progress * 4), style: .continuous))
                    .shadow(color: .black.opacity(0.14 * progress), radius: 18, x: -4)
                    .offset(x: shift)
                    .ignoresSafeArea()
            }
            .gesture(open ? drawerDrag(width: width) : nil)
        }
        .sheet(isPresented: Binding { agentSheet != nil } set: { if !$0 { agentSheet = nil } }) {
            if let agentId = agentSheet {
                AgentSheet(agentId: agentId, selectAgent: { agentSheet = $0 }) {
                    agentSheet = nil
                    show(.thread(agentId))
                }
                    .id(agentId)
                    .presentationDetents([.medium, .large])
                    .presentationBackground(.boneRaised)
            }
        }
        .sensoryFeedback(.pick, trigger: opened)
        .sensoryFeedback(.pick, trigger: page.tab)
        .onAppear { withAnimation(Motion.settle.delay(0.35)) { arrived = true } }
        .onChange(of: page, initial: true) {
            if page.tab == .dadi { dadiPage = page }
        }
        .onChange(of: page.tab, initial: true) { AppOrientation.allow(OrientationPolicy.mask(for: page.tab)) }
        .overlay { RouterCompose(dock: router, active: threads.routing, send: sendToRouter) }
        .toasts(toaster, inset: 64)
        .sensoryFeedback(.done, trigger: router.handedOff)
        .homeToasts(toaster, routerSending: router.sending, openAgent: { agentSheet = $0 })
    }

    /// The five pages in the system tab bar.
    private var dock: some View {
        TabView(selection: tabSelection) {
            Tab(value: HomeView.Tab.dadi) {
                chrome(AgentsTab(page: $page, dadiPage: $dadiPage, filter: $agentsFilter, drafts: drafts, show: show(_:), openDetails: { agentSheet = $0 }), tab: .dadi)
            } label: {
                Label("Agents", image: page.tab == .dadi ? "AgentMarkFill" : "AgentMark")
            }
            .badge(agentsBadge)
            Tab("Planner", systemImage: "calendar", value: HomeView.Tab.planner) {
                chrome(
                    PlannerPage(store: plannerStore, route: $planner, label: $plannerLabel, scrollNow: plannerScrollNow, online: online, message: plannerMessage(_:ready:), reachable: agents.isActive, nameOf: threads.name(of:)),
                    tab: .planner
                )
                .toolbarVisibility(wide ? .hidden : .automatic, for: .tabBar)
            }
            Tab("Ghar", systemImage: "house", value: HomeView.Tab.ghar) {
                chrome(GharPage(store: ghar, filter: $gharFilter), tab: .ghar)
            }
            Tab("Chaavi", systemImage: "key.horizontal", value: HomeView.Tab.chaavi) {
                chrome(ChaaviPage(store: chaavi, creating: $creatingItem), tab: .chaavi)
            }
            Tab("System", systemImage: "server.rack", value: HomeView.Tab.system) {
                chrome(SystemPage(store: system, focus: $systemFocus, nameOf: threads.name(of:), online: online), tab: .system)
            }
        }
        .tabBarMinimizeBehavior(page.isThread ? .onScrollUp : .onScrollDown)
        .tabViewBottomAccessory(isEnabled: !wide) {
            DockAccessory(presentation: presentation, router: router, active: threads.routing, online: online, thread: threadAccessory)
                .denseDynamicType()
        }
        .tint(.sageDeep)
        .environment(reselect)
        .background { TabReselectProbe(reselected: reselected) }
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

    /// The open thread's composer for the dock's accessory, with its own draft.
    private var threadAccessory: ThreadAccessory? {
        guard case .thread(let agentId) = page else { return nil }
        return ThreadAccessory(name: threads.name(of: agentId), draft: drafts.draft(for: agentId))
    }

    /// What the dock's accessory shows for the open page.
    private var presentation: DockPresentation {
        DockPresentation.of(page: page)
    }

    /// The Agents tab's badge: Ankur's unread replies.
    private var agentsBadge: Int { threads.unread }

    /// Hands the composer's words to the router and toasts where they went. A
    /// failed run keeps the draft, copies it to the clipboard and toasts the
    /// router's own words; tapping the toast reopens the composer.
    private func sendToRouter() {
        router.send(threads: threads, files: fileStore) { messages in
            guard let first = messages.first else { return }
            let agent = first.toAgentId
            toaster.show(Toast(key: "routed", title: "Sent to \(threads.name(of: agent))", detail: first.content, symbol: "checkmark.circle.fill") { show(.thread(agent)) })
        } failed: { message in
            UIPasteboard.general.string = router.draft
            toaster.show(Toast(key: "router-send-failed", title: "Not sent, copied to your clipboard", detail: message, symbol: "exclamationmark.triangle.fill", failure: true) { router.compose() })
        }
    }

    /// A page on the field under its floating bar, running the full height
    /// of the screen.
    private func chrome(_ content: some View, tab: HomeView.Tab) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { FieldBloom() }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .safeAreaBar(edge: .top) {
                HomeTopBar(tab: tab, shown: tab == .dadi ? dadiPage : tab.home, title: title(of: tab == .dadi ? dadiPage : tab.home), planner: $planner, plannerLabel: plannerLabel, wide: wide, arrived: arrived, routing: threads.routing, toggleDrawer: { set(open: !open) }, openDetails: { agentSheet = $0 }, newItem: { creatingItem = true })
            }
    }

    /// The page's name for its bubble; the Agents list has none, its search sits beside the menu button.
    private func title(of page: HomeView.Page) -> String? {
        switch page {
        case .dadi: nil
        case .thread(let agentId): threads.name(of: agentId)
        case .planner: "Planner"
        case .ghar: "Ghar"
        case .chaavi: "Chaavi"
        case .system: "System"
        }
    }

    /// The dock's selection: choosing Dadi goes back to the thread it had open.
    private var tabSelection: Binding<HomeView.Tab> {
        Binding {
            page.tab
        } set: { next in
            guard next != page.tab else { return }
            dismissKeyboard()
            page = next == .dadi ? dadiPage : next.home
        }
    }

    /// Opens the thread of the agent a Planner item belongs to, with Ankur's RSVP ready in its composer when given.
    private func plannerMessage(_ agentId: String, ready text: String?) {
        if let text { drafts.draft(for: agentId).text = text }
        show(.thread(agentId))
    }

    /// Opens `next`, in its own tab; a thread whose messages are not held yet is read first, so it never slides in empty.
    private func show(_ next: HomeView.Page) {
        if case .thread(let agentId) = next, threads.history[agentId] == nil { Task { await threads.preloadThread(agentId: agentId); withAnimation(Motion.settle) { (dadiPage, page) = (next, next) } }; return }
        withAnimation(Motion.settle) {
            if next.tab == .dadi { dadiPage = next }
            page = next
        }
    }

    private func set(open next: Bool) {
        if next { dismissKeyboard() }
        if next != open { opened += 1 }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            open = next
            drag = 0
        }
    }

    /// Follows the finger from the left edge (or anywhere while open) and
    /// settles by the predicted end, so a flick opens or closes it.
    private func drawerDrag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if !open && drag == 0 { dismissKeyboard() }
                swiping = true
                drag = value.translation.width
            }
            .onEnded { value in
                let end = (open ? width : 0) + value.predictedEndTranslation.width
                set(open: end > width / 2)
                Task {
                    do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                    swiping = false
                }
            }
    }
}

/// Puts the keyboard away, whichever field has it.
@MainActor
private func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
