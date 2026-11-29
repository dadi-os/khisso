import SwiftUI

/// The Agents tab in landscape (956 x 440 pt on the Pro Max): master and detail side by side, as a pure content view the shell
/// mounts with no navigation chrome. The list keeps about two fifths of the width with the same cards, the search and the filters
/// as chips over it; the open agent's card is tinted. The detail is that agent's thread (messages, status pill and its
/// composer at the foot of the pane), or a quiet empty state while none is chosen. Choosing a card swaps the detail in place
/// without a push; a thread whose messages are not held yet is read first, so it never appears empty. Holding a card or a
/// message lifts it, as in portrait.
///
/// The thread is passed in, since features do not use each other: the shell gives `thread` the same `ThreadView` it pushes
/// in portrait, set for a pane (its composer always shown, as there is no dock).
struct AgentsLandscape<Detail: View>: View {
    /// What the list is narrowed to; the same filter the portrait drawer sets.
    @Binding var filter: AgentGroups.Filter
    /// The agent whose thread the detail shows; nil shows the empty detail. Bind it to the Agents tab's open thread, so
    /// turning the phone keeps the same thread open.
    @Binding var selection: String?
    /// Opens an agent's sheet.
    let details: (String) -> Void
    /// The thread of an agent, for the detail pane.
    @ViewBuilder let thread: (String) -> Detail

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    /// - Parameters:
    ///   - filter: the list's filter, shared with the portrait drawer.
    ///   - selection: the open thread's agent, shared with the portrait stack.
    ///   - details: opens an agent's sheet.
    ///   - thread: the thread view for an agent, laid out for a pane.
    init(filter: Binding<AgentGroups.Filter>, selection: Binding<String?>, details: @escaping (String) -> Void, @ViewBuilder thread: @escaping (String) -> Detail) {
        _filter = filter
        _selection = selection
        self.details = details
        self.thread = thread
    }

    var body: some View {
        SplitPane(leadingShare: 0.42) {
            AgentsView(threads: threads.threads, filter: $filter, running: agents.running(of:), error: threads.error, loading: !threads.loaded, reload: { await threads.load() }, open: select, details: details, markRead: { agentId in Task { await threads.markAllRead(agentId: agentId) } }, selected: selection, pane: true)
                .task(id: threads.threads.prefix(ThreadsStore.warmThreads).map(\.agentId)) { await threads.warmHistories() }
        } trailing: {
            ZStack {
                if let selection {
                    thread(selection)
                        .id(selection)
                        .transition(.opacity)
                } else {
                    EmptyState(title: "Choose an agent", detail: "Its thread opens here, with its composer at the foot.")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                }
            }
            .animation(Motion.fast, value: selection)
        }
        .sensoryFeedback(.pick, trigger: selection)
    }

    /// Shows `agentId`'s thread in the detail, reading its messages first when none are held.
    private func select(_ agentId: String) {
        guard threads.history[agentId] == nil else { return selection = agentId }
        Task {
            await threads.preloadThread(agentId: agentId)
            selection = agentId
        }
    }
}
