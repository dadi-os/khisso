import SwiftUI

/// The Agents tab turned to landscape: `AgentsLandscape` with the thread of the agent open in portrait, so turning the phone
/// keeps the same thread; choosing a card opens that thread the way a tap does in portrait, and turning back shows it pushed.
/// The thread is laid out for a pane: no dock, its composer at the foot.
struct AgentsLandscapeTab: View {
    @Binding var page: HomeView.Page
    /// What the Agents tab shows: the list or a thread, kept while another tab is open.
    @Binding var dadiPage: HomeView.Page
    @Binding var filter: AgentGroups.Filter
    /// Each thread's draft, shared with portrait.
    let drafts: ThreadDrafts
    /// Opens a page in its own tab.
    let show: (HomeView.Page) -> Void
    /// Opens the sheet of an agent.
    let openDetails: (String) -> Void

    @Environment(ThreadsStore.self) private var threads

    var body: some View {
        AgentsLandscape(filter: $filter, selection: selection, details: openDetails) { agentId in
            ThreadView(agentId: agentId, draft: drafts.draft(for: agentId), history: threads.history[agentId], docked: false) {
                openDetails(agentId)
            }
        }
    }

    /// The open thread's agent, set by choosing a card.
    private var selection: Binding<String?> {
        Binding {
            if case .thread(let agentId) = dadiPage { agentId } else { nil }
        } set: { agentId in
            show(agentId.map(HomeView.Page.thread) ?? .dadi)
        }
    }
}
