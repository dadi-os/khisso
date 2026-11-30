import SwiftUI

/// AgentRow is an agent in the Agents list (not working, not waiting, nothing unread, nothing open): its tile, its full name
/// wrapping as it must, when it last wrote and the start of that message, nothing when it has no thread with Ankur; a stopped
/// agent says so. It is a system navigation link, so the stack pushes its thread and the split view selects it.
struct AgentRow: View {
    let entry: AgentEntry

    var body: some View {
        NavigationLink(value: entry.id) {
            HStack(alignment: entry.thread == nil ? .center : .top, spacing: Spacing.x3) {
                AgentTile(name: entry.name, icon: entry.icon, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Spacing.x2)
                        if let thread = entry.thread { Text(AgentGroups.when(thread.lastAt)).font(.caption).foregroundStyle(.secondary) }
                    }
                    if entry.presence.state == .stopped {
                        Label(stopped, systemImage: "stop.fill").font(.caption.weight(.semibold)).foregroundStyle(Color.lateInk)
                    }
                    if let thread = entry.thread {
                        Text((thread.fromUser ? "You: " : "") + Agent.preview(thread.lastMessage)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .tag(entry.id)
        .accessibilityLabel(entry.name)
        .accessibilityValue(value)
        .accessibilityIdentifier("agent-card")
    }

    private var stopped: String { entry.presence.since.map { "Stopped \(AgentTime.relative($0, now: .now))" } ?? "Stopped" }

    private var value: String {
        [entry.thread.map { AgentGroups.when($0.lastAt) }, entry.presence.state == .stopped ? stopped : nil,
         entry.thread.map { Agent.preview($0.lastMessage) }].compactMap { $0 }.joined(separator: ", ")
    }
}
