import SwiftUI

/// The thread's title, as thaali's header draws it: one small line with the agent's glass orb and its full name, no status
/// sentence, in a glass capsule beside the system's back and menu buttons (the bar fades the messages under all three); the
/// button opens the agent's sheet.
struct ThreadHeader: View {
    let agentId: String
    /// Opens the agent's sheet.
    let open: () -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    var body: some View {
        let name = threads.name(of: agentId)
        let inset: CGFloat = 7
        Button(action: open) {
            HStack(spacing: Spacing.x2) {
                AgentTile(icon: agents.icon(of: agentId), size: 32)
                Text(name).font(.body.weight(.semibold)).foregroundStyle(.ink).lineLimit(1)
            }
            .padding(.vertical, inset)
            .padding(.leading, inset)
            .padding(.trailing, Spacing.x5)
            .frame(maxWidth: 290)
            .frostedBacking(.capsule)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityHint("Opens the agent's details")
        .accessibilityIdentifier("thread-header")
    }
}
