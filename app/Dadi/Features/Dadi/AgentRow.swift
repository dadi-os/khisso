import SwiftUI

/// AgentRow is an agent in the Agents list (everyone with nothing unread: working, waiting and idle together), drawn as
/// Thaali's rail draws a conversation, straight on the field rather than on a white card: its name, with the busy mark in a
/// slot before it while it works or waits (NameStatus); when it last wrote on the right; and one line under the name. That
/// line is what the agent is doing now while it works or waits (Hath's own sentence, in the state's tone), and one line of its
/// last message at rest (nothing when it has no thread with the owner). The name wraps as it must. A stopped agent looks idle. The
/// page makes it a tap and a hold of its own.
struct AgentRow: View {
    let entry: AgentEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                NameStatus(state: entry.presence.state) {
                    Text(entry.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Spacing.x2)
                if let thread = entry.thread { Text(AgentGroups.when(thread.lastAt)).font(.meta).foregroundStyle(.inkFaint) }
            }
            if let doing = entry.doing {
                Text(doing).font(.subtext).foregroundStyle(entry.presence.state == .working ? Color.sageText : .tideText).lineLimit(1)
                    .contentTransition(.opacity)
            } else if let thread = entry.thread {
                Text((thread.fromUser ? "You: " : "") + Agent.preview(thread.lastMessage)).font(.subtext).foregroundStyle(.inkMuted).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.name)
        .accessibilityValue(entry.spoken)
        .accessibilityIdentifier("agent-card")
    }
}
