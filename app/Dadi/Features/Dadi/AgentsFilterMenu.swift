import SwiftUI

/// The Agents filter menu in the navigation bar, on the list and in a thread: the agents with replies Ankur has not read,
/// each opening its thread at once (or All caught up), then what the list shows, each choice with how many agents it keeps.
/// The button fills while the list is narrowed, as Mail's filter does.
struct AgentsFilterMenu: View {
    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    let filter: AgentGroups.Filter
    /// Opens an agent's thread, in place of the one open.
    let open: (String) -> Void
    /// Narrows the list and shows it.
    let choose: (AgentGroups.Filter) -> Void

    private var unread: [ThreadSummary] { threads.threads.filter { $0.unread > 0 } }

    private func agentCount(_ count: Int) -> String {
        count == 1 ? "1 agent" : "\(count) agents"
    }

    var body: some View {
        Menu {
            Section("Unread") {
                if unread.isEmpty {
                    Text(threads.loaded ? "All caught up" : "Reading\u{2026}")
                } else {
                    ForEach(unread) { thread in
                        Button { open(thread.agentId) } label: {
                            Text(thread.agentName)
                            Text("\(thread.unread) unread")
                        }
                        .accessibilityIdentifier("menu-unread")
                    }
                }
            }
            Section("Show") {
                ForEach(AgentGroups.Filter.allCases) { option in
                    Toggle(isOn: Binding { filter == option } set: { _ in choose(option) }) {
                        Text(option.rawValue)
                        Text(agentCount(option.count(in: threads.threads) { agents.presence(of: $0).state }))
                    }
                }
            }
        } label: {
            Label("Filter agents", systemImage: filter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        .badge(unread.count)
        .sensoryFeedback(.pick, trigger: filter)
    }
}
