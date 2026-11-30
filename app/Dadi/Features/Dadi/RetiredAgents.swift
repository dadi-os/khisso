import SwiftUI

/// RetiredAgents lists the agents Hath no longer runs (`active` false), by name; a tap opens that agent's thread history. It
/// opens from the Agents filter menu, as a sheet.
struct RetiredAgents: View {
    @Environment(AgentsStore.self) private var agents
    @Environment(\.dismiss) private var dismiss
    /// Opens a retired agent's thread, once the sheet is closed.
    let open: (String) -> Void

    private var retired: [AgentRecord] { agents.agents.values.filter { !$0.active }.sorted { $0.name < $1.name } }

    var body: some View {
        NavigationStack {
            List(retired) { agent in
                Button { dismiss(); open(agent.id) } label: {
                    HStack(spacing: Spacing.x3) {
                        AgentTile(name: agent.name, icon: agent.icon, size: 34).opacity(0.7)
                        Text(agent.name).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .buttonStyle(.plain)
            }
            .overlay {
                if retired.isEmpty { ContentUnavailableView("No retired agents", systemImage: "archivebox") }
            }
            .navigationTitle("Retired Agents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
