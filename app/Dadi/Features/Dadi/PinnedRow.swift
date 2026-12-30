import SwiftUI

/// PinnedRow is one pinned agent (an agent with replies the owner has not read, and nobody else): its full name, wrapping as it
/// must, with the busy mark in a slot before it while it also works or waits (NameStatus), and its unread count in a bubble on
/// the right edge, centred against the name however many lines it takes. Nothing else: what the agent is doing is in the hold
/// menu's Stop and VoiceOver, which hears the name, the state and the count. The page makes it a tap and a hold.
struct PinnedRow: View {
    let entry: AgentEntry

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.x3) {
            NameStatus(state: entry.presence.state) {
                Text(entry.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            UnreadBubble(count: entry.unread)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.name)
        .accessibilityValue(entry.spoken)
        .accessibilityIdentifier("agent-tile")
    }
}
