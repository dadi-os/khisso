import SwiftUI

/// The Agents tab: where the width is regular (the Pro Max turned to landscape) a system split view with the list in the
/// sidebar and the open thread as the detail; elsewhere a navigation stack where selecting an agent pushes its thread, with
/// the system's back button and edge swipe. The selection follows `dadiPage`, so a re-tap of
/// the tab and a toast open threads the same way. A thread whose messages are held (the
/// newest are read ahead) opens at once, laid out from its first frame; any other is read first.
struct AgentsTab: View {
    @Binding var page: HomeView.Page
    /// What the Agents tab shows: the list or a thread, kept while another tab is open.
    @Binding var dadiPage: HomeView.Page
    /// Each thread's draft, which the thread's composer writes into.
    let drafts: ThreadDrafts
    /// True when the tab bar's accessory is off (landscape): Talk to Dadi is a toolbar button.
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

    var body: some View {
        content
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
        AgentsView(entries: AgentEntry.all(agents: agents, threads: threads), error: threads.error, problems: HomeProblems.lines(threads: threads, agents: agents), loading: !threads.loaded, reload: {
            agents.forgetStop()
            await threads.load()
        }, selection: selection, details: openDetails, markRead: { agentId in
            Task { await threads.markAllRead(agentId: agentId) }
        })
        .task(id: threads.threads.prefix(ThreadsStore.warmThreads).map(\.agentId)) { await threads.warmHistories() }
        .task(id: threads.history.count) {
            for (agentId, history) in threads.history { await MessageCache.shared.prepare(ThreadRow.texts(history.items, agentId: agentId)) }
        }
        .toolbar {
            if wide {
                ToolbarItem(placement: .topBarLeading) { talkButton }
            }
            DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
        }
    }

    /// An agent's thread, which brings its own bar (back, the agent, one menu) and hides the tab bar.
    private func thread(_ agentId: String) -> some View {
        ThreadView(agentId: agentId, draft: drafts.draft(for: agentId)) { openDetails($0) }
        .id(agentId)
    }

    /// The open thread's agent; choosing one opens it the way every other way in does.
    private var selection: Binding<String?> {
        Binding {
            if case .thread(let agentId) = dadiPage { agentId } else { nil }
        } set: { agentId in
            show(agentId.map(HomeView.Page.thread) ?? .dadi)
        }
    }

    private var talkButton: some View {
        Button(action: talk) {
            DadiMark(size: 26, active: threads.routing)
        }
        .disabled(!online)
        .accessibilityLabel("Talk to Dadi")
    }
}
