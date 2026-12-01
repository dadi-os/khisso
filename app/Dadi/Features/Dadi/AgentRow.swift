import SwiftUI

/// AgentRow is an agent in the Agents list (not working, not waiting, nothing unread), drawn as Thaali's rail draws a
/// conversation, straight on the field rather than on a white card: its glass orb, its full name wrapping as it must, when
/// it last wrote and one line of that message (nothing when it has no thread with Ankur); a stopped agent looks idle. The page makes it a
/// tap and a hold of its own.
struct AgentRow: View {
    let entry: AgentEntry

    var body: some View {
        Group {
            HStack(alignment: entry.thread == nil ? .center : .top, spacing: Spacing.x4) {
                AgentTile(icon: entry.icon, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Spacing.x2)
                        if let thread = entry.thread { Text(AgentGroups.when(thread.lastAt)).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    if let thread = entry.thread {
                        Text((thread.fromUser ? "You: " : "") + Agent.preview(thread.lastMessage)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
        .accessibilityLabel(entry.name)
        .accessibilityValue(value)
        .accessibilityIdentifier("agent-card")
    }

    private var value: String {
        [entry.thread.map { AgentGroups.when($0.lastAt) }, entry.thread.map { Agent.preview($0.lastMessage) }].compactMap { $0 }.joined(separator: ", ")
    }
}
