import SwiftUI

/// AgentRow is an agent in the Agents list (everyone with nothing unread: working, waiting and idle together), drawn as
/// Thaali's rail draws a conversation, straight on the field rather than on a white card: its glass orb, with the busy mark
/// on its shoulder while it works or waits; its full name wrapping as it must; when it last wrote; and one line under the
/// name. That line is what the agent is doing now while it works or waits (Hath's own sentence, in the state's tone), and
/// one line of its last message at rest (nothing when it has no thread with Ankur). A stopped agent looks idle. The page
/// makes it a tap and a hold of its own.
struct AgentRow: View {
    let entry: AgentEntry

    /// The orb's side.
    static let orb: CGFloat = 40

    var body: some View {
        HStack(alignment: entry.thread == nil && entry.doing == nil ? .center : .top, spacing: Spacing.x4) {
            AgentTile(icon: entry.icon, size: Self.orb)
                .overlay(alignment: .bottomTrailing) {
                    if entry.isBusy { WorkingMark(waiting: entry.presence.state == .waiting, scale: 0.7).offset(x: Spacing.x2, y: Spacing.x1) }
                }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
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
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.name)
        .accessibilityValue(value)
        .accessibilityIdentifier("agent-card")
    }

    /// What VoiceOver says after the name: the state and what it is doing while busy, else when it last wrote and what.
    private var value: String {
        if let doing = entry.doing { return [entry.presence.state.words, doing == entry.presence.state.label ? nil : doing].compactMap { $0 }.joined(separator: ", ") }
        return [entry.thread.map { AgentGroups.when($0.lastAt) }, entry.thread.map { Agent.preview($0.lastMessage) }].compactMap { $0 }.joined(separator: ", ")
    }
}
