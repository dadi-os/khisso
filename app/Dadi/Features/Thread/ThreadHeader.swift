import SwiftUI

/// The thread's title, as thaali's header draws it: one small line with the agent's glass orb and its full name, no status
/// sentence, in a glass capsule beside the system's back and menu buttons (the bar fades the messages under all three); the
/// pill opens the agent's sheet. It is a tap on a plain view rather than a `Button`: as the principal toolbar item a button
/// gets the system's title treatment, a small chevron beside the name, which Ankur did not want.
struct ThreadHeader: View {
    let agentId: String
    /// Opens the agent's sheet.
    let open: () -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    var body: some View {
        let name = threads.name(of: agentId)
        let inset: CGFloat = 7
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
        .contentShape(.capsule)
        .onTapGesture(perform: open)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .accessibilityLabel(name)
        .accessibilityHint("Opens the agent's details")
        .accessibilityIdentifier("thread-header")
    }
}
