import SwiftUI

/// AgentPeekCard is what holding a Now tile or an Agents row lifts, the system's context-menu preview: the agent's glass tile,
/// its full name, the one line of what it is doing (in the line's own colour), then when it last wrote and the start of that
/// message. A card of its own rather than a lifted copy of the cell, whose icon and text float without a ground.
struct AgentPeekCard: View {
    let entry: AgentEntry

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            HStack(alignment: .center, spacing: Spacing.x3) {
                AgentTile(icon: entry.icon, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).font(.headline).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true)
                    if !entry.line.isEmpty {
                        Text(entry.line).font(.subheadline).foregroundStyle(tone).lineLimit(1)
                    }
                }
            }
            if let thread = entry.thread {
                Hairline()
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    Text(AgentGroups.when(thread.lastAt)).font(.footnote).foregroundStyle(.secondary)
                    Text((thread.fromUser ? "You: " : "") + Agent.preview(thread.lastMessage))
                        .font(.callout)
                        .foregroundStyle(.ink)
                        .lineLimit(3)
                }
            }
        }
        .padding(Spacing.x5)
        .frame(width: 320, alignment: .leading)
        .background(Color(.systemBackground))
    }

    /// The line's colour as the tile draws it: sage while working, tide while waiting, late ink when stopped, else secondary.
    private var tone: Color {
        switch entry.presence.state {
        case .working: .sageText
        case .waiting: .tideText
        case .stopped: .lateInk
        case .idle: .secondary
        }
    }
}
