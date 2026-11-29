import SwiftUI

/// Chats, with the open thread pushed on it. The stack follows `dadiPage`, so opening a thread, the edge-swipe back and a
/// re-tap of the Chats tab are all the system's push and pop, and a thread brings its own composer with its page.
struct ChatsTab: View {
    @Binding var page: HomeView.Page
    /// What the Chats tab shows: the list or a thread, kept while another tab is open.
    @Binding var dadiPage: HomeView.Page
    @Binding var filter: ChatGroups.Filter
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
            ChatsRoute.path(for: dadiPage)
        } set: { path in
            let next = ChatsRoute.page(for: path)
            dadiPage = next
            if page.tab == .dadi { page = next }
        }) {
            ChatsView(threads: threads.threads, filter: $filter, running: agents.running(of:), error: threads.error, loading: !threads.loaded, retry: { Task { await threads.load() } }) { agentId in
                Task {
                    await threads.preloadThread(agentId: agentId)
                    show(.thread(agentId))
                }
            } details: { agentId in
                openDetails(agentId)
            }
            .background { FieldBloom() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { agentId in
                ThreadView(agentId: agentId, draft: drafts.draft(for: agentId), history: threads.history[agentId]) {
                    openDetails(agentId)
                }
                .background { FieldBloom() }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
    }
}
