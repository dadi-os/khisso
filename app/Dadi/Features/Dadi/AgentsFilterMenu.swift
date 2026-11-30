import SwiftUI

/// The Agents filter menu in the navigation bar, on the page and in a thread: one glass button. Its menu lists the agents with
/// replies Ankur has not read, each opening its thread at once; a Show choice (All, Working, Waiting, Unread, Idle, Stopped, each
/// with how many agents it keeps); Retired Agents; and the legend of the marks. The button fills and names the choice while it
/// narrows the page, as Mail's filter does.
struct AgentsFilterMenu: View {
    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    let filter: AgentGroups.Filter
    /// Opens an agent's thread, in place of the one open.
    let open: (String) -> Void
    /// Narrows the page and shows it.
    let choose: (AgentGroups.Filter) -> Void
    /// Opens the Retired Agents sheet.
    let retired: () -> Void
    /// Opens the legend of the marks.
    let legend: () -> Void

    var body: some View {
        let entries = AgentEntry.all(agents: agents, threads: threads)
        let unread = entries.filter { $0.unread > 0 }.sorted { $0.name < $1.name }
        Menu {
            if !unread.isEmpty {
                Section("Unread") {
                    ForEach(unread) { entry in
                        Button { open(entry.id) } label: {
                            Text(entry.name)
                            Text("\(entry.unread) unread")
                        }
                        .accessibilityIdentifier("menu-unread")
                    }
                }
            }
            Picker("Show", selection: Binding { filter } set: { choose($0) }) {
                ForEach(AgentGroups.Filter.allCases) { option in
                    Label("\(option.rawValue)  \(option.count(in: entries))", systemImage: option.symbol).tag(option)
                }
            }
            .pickerStyle(.inline)
            Section {
                Button { retired() } label: { Label("Retired Agents · \(agents.agents.values.filter { !$0.active }.count)", systemImage: "archivebox") }
                Button { legend() } label: { Label("What the Marks Mean", systemImage: "info.circle") }
            }
        } label: {
            if filter == .all {
                Label("Filter agents", systemImage: "line.3.horizontal.decrease").labelStyle(.iconOnly)
            } else {
                Label(filter.rawValue, systemImage: "line.3.horizontal.decrease.circle.fill").labelStyle(.titleAndIcon)
            }
        }
        .accessibilityIdentifier("filter-menu")
        .accessibilityLabel("Filter agents")
        .accessibilityValue(filter == .all ? "" : filter.rawValue)
        .sensoryFeedback(.pick, trigger: filter)
    }
}
