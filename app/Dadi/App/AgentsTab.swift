import SwiftUI

/// Agents, with the open thread pushed on it. The stack follows `dadiPage`, so opening a thread, the edge-swipe back and a
/// re-tap of the Agents tab are all the system's push and pop, and a thread brings its own composer with its page. A thread
/// whose messages are held (the newest are read ahead) pushes at once, laid out from its first frame; any other is read first.
struct AgentsTab: View {
    @Binding var page: HomeView.Page
    /// What the Agents tab shows: the list or a thread, kept while another tab is open.
    @Binding var dadiPage: HomeView.Page
    @Binding var filter: AgentGroups.Filter
    /// Each thread's draft, which the thread's composer writes into.
    let drafts: ThreadDrafts
    /// Opens a page in its own tab.
    let show: (HomeView.Page) -> Void
    /// Opens the sheet of an agent.
    let openDetails: (String) -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    var body: some View {
        NavigationStack(path: Binding {
            AgentsRoute.path(for: dadiPage)
        } set: { path in
            let next = AgentsRoute.page(for: path)
            dadiPage = next
            if page.tab == .dadi { page = next }
        }) {
            AgentsView(threads: threads.threads, filter: $filter, running: agents.running(of:), error: threads.error, loading: !threads.loaded, reload: { await threads.load() }) { agentId in
                show(.thread(agentId))
            } details: { agentId in
                openDetails(agentId)
            } markRead: { agentId in
                Task { await threads.markAllRead(agentId: agentId) }
            }
            .background { FieldBloom() }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: threads.threads.prefix(ThreadsStore.warmThreads).map(\.agentId)) { await threads.warmHistories() }
            .navigationDestination(for: String.self) { agentId in
                ThreadView(agentId: agentId, draft: drafts.draft(for: agentId), history: threads.history[agentId]) {
                    openDetails(agentId)
                }
                .background { FieldBloom() }
                .background { SwipeBack() }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
    }
}
