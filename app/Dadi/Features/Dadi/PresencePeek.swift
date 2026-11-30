import SwiftUI

/// PresencePeek is what a hold on a tile or row lifts: the agent, its state in words (and what it is doing or waiting on), and
/// the start of its newest message.
struct PresencePeek: View {
    let entry: AgentEntry

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            HStack(spacing: Spacing.x3) {
                AgentTile(icon: entry.icon, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text(state).font(.subheadline).foregroundStyle(entry.presence.state == .working ? Color.sageText : entry.presence.state == .waiting ? Color.tideText : .secondary)
                }
            }
            if let thread = entry.thread {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    Text(AgentGroups.when(thread.lastAt)).font(.footnote).foregroundStyle(.secondary)
                    Text((thread.fromUser ? "You: " : "") + Agent.preview(thread.lastMessage)).font(.callout).lineLimit(4)
                }
            }
        }
        .padding(Spacing.x4)
        .frame(width: 340, alignment: .leading)
    }

    private var state: String {
        switch entry.presence.state {
        case .working: entry.line
        case .waiting: entry.presence.activity ?? entry.line
        case .stopped: "Stopped"
        case .idle: entry.unread > 0 ? "Idle · \(entry.unread) unread" : "Idle"
        }
    }
}
