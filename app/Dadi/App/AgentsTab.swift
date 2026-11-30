import SwiftUI

/// The Agents tab: where the width is regular (the Pro Max turned to landscape) a system split view with the list in the
/// sidebar and the open thread as the detail; elsewhere a navigation stack where selecting an agent pushes its thread, with
/// the system's back button and edge swipe. The selection follows `dadiPage`, so a re-tap of
/// the tab, the filter menu's unread rows and a toast all open threads the same way. A thread whose messages are held (the
/// newest are read ahead) opens at once, laid out from its first frame; any other is read first.
struct AgentsTab: View {
    @Binding var page: HomeView.Page
    /// What the Agents tab shows: the list or a thread, kept while another tab is open.
    @Binding var dadiPage: HomeView.Page
    @Binding var filter: AgentGroups.Filter
    /// Each thread's draft, which the thread's composer writes into.
    let drafts: ThreadDrafts
    /// True when the tab bar's accessory is off (landscape): the thread keeps its composer at its foot and Talk to Dadi is a
    /// toolbar button.
    let wide: Bool
    /// False while dadi is out of reach.
    let online: Bool
    /// Opens a page in its own tab.
    let show: (HomeView.Page) -> Void
    /// Opens the sheet of an agent.
    let openDetails: (String) -> Void
    /// Opens the Talk to Dadi composer.
    let talk: () -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    @Environment(\.horizontalSizeClass) private var widthClass
    /// The split view's columns: the list stays beside the thread, as Mail keeps its mailbox beside a message.
    @State private var columns = NavigationSplitViewVisibility.all
    /// True while the legend of the marks is up.
    @State private var legend = false
    /// True while the Retired Agents sheet is up.
    @State private var retired = false

    var body: some View {
        content
            .sheet(isPresented: $legend) { PresenceLegend() }
            .sheet(isPresented: $retired) { RetiredAgents { show(.thread($0)) } }
    }

    /// The split view or the stack, by the width.
    @ViewBuilder
    private var content: some View {
        if widthClass == .regular {
            NavigationSplitView(columnVisibility: $columns) {
                list.navigationSplitViewColumnWidth(min: 360, ideal: 380, max: 400)
            } detail: {
                if let agentId = selection.wrappedValue {
                    thread(agentId)
                } else {
                    ContentUnavailableView {
                        Label("Choose an agent", systemImage: "bubble.left.and.text.bubble.right")
                    } description: {
                        Text("Its thread opens here.")
                    }
                }
            }
        } else {
            NavigationStack(path: Binding {
                selection.wrappedValue.map { [$0] } ?? []
            } set: { path in
                selection.wrappedValue = path.last
            }) {
                list
                    .fieldGround()
                    .navigationDestination(for: String.self) { thread($0).fieldGround() }
            }
        }
    }


    /// The agents, with Talk to Dadi in the bar while the accessory is off.
    private var list: some View {
        AgentsView(entries: AgentEntry.all(agents: agents, threads: threads), filter: $filter, error: threads.error, loading: !threads.loaded, reload: { await threads.load() }, selection: selection, details: openDetails, markRead: { agentId in
            Task { await threads.markAllRead(agentId: agentId) }
        }, legend: { legend = true })
        .task(id: threads.threads.prefix(ThreadsStore.warmThreads).map(\.agentId)) { await threads.warmHistories() }
        .toolbar {
            if wide {
                ToolbarItem(placement: .topBarLeading) { talkButton }
            }
            ToolbarItem(placement: .topBarTrailing) { filterMenu }
        }
    }

    /// An agent's thread with its bar: the routing mark while Dadi routes, the filter menu (on its own page) and the agent's details.
    private func thread(_ agentId: String) -> some View {
        ThreadView(agentId: agentId, draft: drafts.draft(for: agentId), history: threads.history[agentId], docked: !wide) {
            openDetails(agentId)
        }
        .id(agentId)
        .toolbar {
            if threads.routing {
                ToolbarItem(placement: .topBarTrailing) { DadiMark(size: 26, active: true) }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            if widthClass != .regular {
                ToolbarItem(placement: .topBarTrailing) { filterMenu }
            }
            ToolbarItem(placement: .principal) {
                ThreadHeader(agentId: agentId) { openDetails(agentId) }
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    /// The open thread's agent; choosing one opens it the way every other way in does.
    private var selection: Binding<String?> {
        Binding {
            if case .thread(let agentId) = dadiPage { agentId } else { nil }
        } set: { agentId in
            show(agentId.map(HomeView.Page.thread) ?? .dadi)
        }
    }

    private var filterMenu: some View {
        AgentsFilterMenu(filter: filter) { agentId in
            show(.thread(agentId))
        } choose: { next in
            withAnimation(Motion.snap) { filter = next }
            show(.dadi)
        } retired: { retired = true } legend: { legend = true }
    }

    private var talkButton: some View {
        Button(action: talk) {
            DadiMark(size: 26, active: threads.routing)
        }
        .disabled(!online)
        .accessibilityLabel("Talk to Dadi")
    }
}
