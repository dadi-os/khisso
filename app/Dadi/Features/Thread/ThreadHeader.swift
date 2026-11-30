import SwiftUI

/// The thread's title as Messages draws a contact: the agent's tile over its name with a small chevron, one button that opens
/// the agent's sheet (its details, what it is doing, Stop). Custom because the system title cannot hold a picture over text;
/// the glass, the button, its bar slot and the text styles are the system's; the glass keeps the name legible over a message scrolled under the bar.
struct ThreadHeader: View {
    let agentId: String
    /// Opens the agent's sheet.
    let open: () -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    var body: some View {
        let name = threads.name(of: agentId)
        Button(action: open) {
            VStack(spacing: Spacing.x1) {
                AgentTile(name: name, icon: agents.icon(of: agentId), size: 32)
                HStack(spacing: Spacing.x1) {
                    Text(name).font(.caption.weight(.semibold)).lineLimit(1)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 220)
            .padding(.horizontal, Spacing.x4)
            .padding(.vertical, Spacing.x1)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityHint("Opens the agent's details")
        .accessibilityIdentifier("thread-header")
    }
}
