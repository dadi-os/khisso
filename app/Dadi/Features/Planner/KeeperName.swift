import SwiftUI

/// An agent that keeps or owns a plan or task, named by its avatar (its chosen icon on its hue) and its name, for a
/// sheet's Kept by and Owner rows.
struct KeeperName: View {
    let agent: String
    let actions: PlannerActions

    @Environment(AgentsStore.self) private var agents

    var body: some View {
        HStack(spacing: Spacing.x2) {
            AgentTile(name: actions.name(of: agent), icon: agents.icon(of: agent), size: 22)
            Text(actions.name(of: agent))
        }
    }
}
