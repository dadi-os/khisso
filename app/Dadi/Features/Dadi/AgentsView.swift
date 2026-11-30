import SwiftUI

/// Agents, as Mail lists a mailbox: a plain system list of every agent's conversation, newest first, with system search under
/// the title and the filter menu in the bar. A row has the agent's state dot and name, when it last spoke (the time today,
/// Yesterday, else the day), its last words (what it is doing while it works) and its unread count.
/// A row is a navigation link: it opens the thread beside the list, or pushes it where there is no room (a thread not read
/// ahead is read before it opens); swipe right marks it read, swipe
/// left opens the agent's details, and holding it opens the system context menu. Talking to Dadi is the tab bar's
/// accessory, not this page.
struct AgentsView: View {
    let threads: [ThreadSummary]
    /// What the filter menu narrowed the list to.
    @Binding var filter: AgentGroups.Filter
    /// What Hath says each agent is doing.
    let presence: (String) -> Presence
    /// Each agent's job ledger, for the overdue answer mark.
    let running: (String) -> AgentRecord.Running
    /// Why the threads could not be read, if they could not.
    let error: String?
    /// True until the first answer.
    let loading: Bool
    /// Reads the threads again, from Try again or a pull.
    let reload: () async -> Void
    /// The agent whose thread is open; setting it opens that thread (reading its messages first when none are held).
    @Binding var selection: String?
    /// Opens an agent's sheet.
    let details: (String) -> Void
    /// Marks an agent's thread read through its newest message.
    let markRead: (String) -> Void

    @State private var query = ""
    /// Regular beside a split view's detail, where the list keeps the open thread selected; compact rows push.
    @Environment(\.horizontalSizeClass) private var widthClass

    var body: some View {
        List(selection: widthClass == .regular ? $selection : nil) {
            if let error, !threads.isEmpty {
                ProblemLabel(error)
                    .listRowSeparator(.hidden)
            }
            if loading {
                ForEach(0..<6, id: \.self) { _ in placeholderRow }
            }
            ForEach(shown) { row($0) }
        }
        .listStyle(.plain)
        .overlay { unavailable }
        .refreshable { await reload() }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search agents")
        .navigationTitle("Agents")
        .navigationSubtitle(filter == .all ? "" : "Showing \(filter.rawValue.lowercased())")
        .animation(Motion.settle, value: shown.map(\.agentId))
        .animation(Motion.snap, value: filter)
    }

    /// The empty, failed and no-match states, as the system draws them.
    @ViewBuilder
    private var unavailable: some View {
        if loading {
            EmptyView()
        } else if let error, threads.isEmpty {
            ContentUnavailableView {
                Label("Agents could not be read", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await reload() } }
                    .buttonStyle(.borderedProminent)
            }
        } else if threads.isEmpty {
            ContentUnavailableView {
                Label { Text("No agents yet") } icon: { Image("AgentMark") }
            } description: {
                Text("Tell Dadi what you need. It lands with the agent who owns it, and its thread opens.")
            }
        } else if shown.isEmpty, !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else if shown.isEmpty {
            ContentUnavailableView {
                Label("No \(filter.rawValue.lowercased()) agents", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No agent is \(filter.rawValue.lowercased()) right now.")
            } actions: {
                Button("Show all") { filter = .all }
            }
        }
    }

    /// The conversations the filter and the search keep, newest first.
    private var shown: [ThreadSummary] {
        AgentGroups.days(threads.filter { filter.keeps($0, state: presence($0.agentId).state) }, matching: query).flatMap(\.threads)
    }

    /// A row's shape with nothing in it yet, drawn redacted while the first read is out.
    private var placeholderRow: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            Text("an-agent-name").font(.headline)
            Text("The last thing the agent said, over two lines of text in the list.").font(.subheadline).lineLimit(2)
        }
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }

    private func row(_ thread: ThreadSummary) -> some View {
        let presence = presence(thread.agentId)
        let overdue = running(thread.agentId).overdue(at: .now)
        return NavigationLink(value: thread.agentId) {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                if presence.state != .idle || overdue {
                    StateDot(state: presence.state, overdue: overdue)
                }
                Text(thread.agentName)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                if overdue {
                    Text("answer overdue").font(.caption.weight(.medium)).foregroundStyle(Color.lateInk)
                }
                Spacer(minLength: Spacing.x2)
                Text(AgentGroups.when(thread.lastAt))
                    .font(.subheadline)
                    .foregroundStyle(thread.unread > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            }
            HStack(alignment: .top, spacing: Spacing.x2) {
                Text(AgentGroups.line(thread, presence: presence))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if thread.unread > 0 {
                    UnreadBadge(count: thread.unread)
                }
            }
        }
        .padding(.vertical, 2)
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .animation(Motion.settle, value: presence.state)
        .animation(Motion.pop, value: thread.unread)
        .tag(thread.agentId)
        .accessibilityLabel(thread.agentName)
        .accessibilityValue([AgentGroups.when(thread.lastAt), AgentGroups.line(thread, presence: presence), thread.unread > 0 ? "\(thread.unread) unread" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier("agent-card")
        .swipeActions(edge: .leading) {
            if thread.unread > 0 {
                Button { markRead(thread.agentId) } label: { Label("Mark read", systemImage: "envelope.open") }
                    .tint(.sageDeep)
            }
        }
        .swipeActions(edge: .trailing) {
            Button { details(thread.agentId) } label: { Label("Details", systemImage: "info.circle") }
                .tint(.gray)
        }
        .contextMenu {
            Button { selection = thread.agentId } label: { Label("Open thread", systemImage: "bubble.left.and.text.bubble.right") }
            Button { details(thread.agentId) } label: { Label("Agent details", systemImage: "info.circle") }
            if thread.unread > 0 {
                Button { markRead(thread.agentId) } label: { Label("Mark read", systemImage: "envelope.open") }
            }
        }
    }
}
