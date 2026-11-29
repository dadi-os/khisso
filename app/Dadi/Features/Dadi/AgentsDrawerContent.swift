import SwiftUI

/// The Agents drawer, one view for the side drawer (on the list and inside a thread) and the landscape leading pane: the agents
/// with replies Ankur has not read, each a row that opens its thread at once (or a calm All caught up), then the filters that
/// narrow the list, each with how many agents it keeps and the chosen one on a sage fill. Talking to Dadi is the dock's, so it
/// is not here. Holding an unread row lifts it with Mark read and Agent details.
struct AgentsDrawerContent: View {
    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    let filter: AgentGroups.Filter
    /// Opens an agent's thread in place of the one open, and closes the drawer.
    let open: (String) -> Void
    /// Opens an agent's sheet.
    let details: (String) -> Void
    /// Narrows the list, goes back to it and closes the drawer.
    let choose: (AgentGroups.Filter) -> Void

    private var unread: [ThreadSummary] { threads.threads.filter { $0.unread > 0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x6) {
            section("Unread") {
                if unread.isEmpty {
                    Text(threads.loaded ? "All caught up" : "Reading\u{2026}")
                        .font(.subheadline)
                        .foregroundStyle(.inkMuted)
                        .padding(.horizontal, Spacing.x2)
                        .frame(minHeight: 44, alignment: .leading)
                } else {
                    ForEach(unread) { row($0) }
                }
            }
            section("Show") {
                ForEach(AgentGroups.Filter.allCases) { option in
                    DrawerRow(title: option.rawValue, detail: "\(option.count(in: threads.threads) { agents.running(of: $0).state })", current: filter == option) { choose(option) }
                }
            }
            if let error = threads.error {
                ProblemLabel(error)
                    .padding(.horizontal, Spacing.x2)
            }
        }
        .padding(.horizontal, Spacing.x3)
        .padding(.top, Spacing.x2)
        .animation(Motion.snap, value: filter)
        .animation(Motion.settle, value: unread.map(\.agentId))
        .sensoryFeedback(.pick, trigger: filter)
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.inkMuted)
                .padding(.horizontal, Spacing.x2)
                .padding(.bottom, Spacing.x1)
            rows()
        }
    }

    private func row(_ thread: ThreadSummary) -> some View {
        let running = agents.running(of: thread.agentId)
        return DrawerRow(title: thread.agentName, leading: AnyView(StateDot(state: running.state, mark: running.mark(at: .now))), detail: "\(thread.unread)", current: false) { open(thread.agentId) }
            .accessibilityIdentifier("drawer-unread")
            .accessibilityLabel("\(thread.agentName), \(thread.unread) unread")
            .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
            .contextMenu {
                Button { Task { await threads.markAllRead(agentId: thread.agentId) } } label: { Label("Mark read", systemImage: "checkmark.circle") }
                Button { details(thread.agentId) } label: { Label("Agent details", systemImage: "info.circle") }
            }
            .transition(.opacity)
    }
}
