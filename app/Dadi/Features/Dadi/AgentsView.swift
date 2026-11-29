import SwiftUI

/// Agents: every agent's conversation as a glass card under the day of its last
/// message (Today, Yesterday, then the date), as thaali's sidebar lists them,
/// under a search field. A row has the agent's name, when it last spoke, its
/// last words and its unread count, and opens with the agent's state dot. Talking to Dadi is the dock, not this page.
struct AgentsView: View {
    let threads: [ThreadSummary]
    /// What the drawer narrowed the list to.
    @Binding var filter: AgentGroups.Filter
    /// What each agent is doing.
    let running: (String) -> AgentRecord.Running
    /// Why the threads could not be read, if they could not.
    let error: String?
    /// True until the first answer.
    let loading: Bool
    /// Reads the threads again.
    let retry: () -> Void
    /// Opens an agent's thread.
    let open: (String) -> Void
    /// Opens an agent's sheet.
    let details: (String) -> Void

    @State private var query = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                if filter != .all {
                    Button { filter = .all } label: {
                        Label("Showing \(filter.rawValue.lowercased()) agents. Show all", systemImage: "line.3.horizontal.decrease")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.sageText)
                            .padding(.horizontal, Spacing.x1)
                            .frame(minHeight: 32)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                if let error {
                    VStack(alignment: .leading, spacing: Spacing.x3) {
                        ProblemLabel(error, font: .callout)
                        Button("Try again", action: retry).buttonStyle(.glass)
                    }
                    .padding(.horizontal, Spacing.x1)
                } else if phase != .ready {
                    PhasePlaceholder(phase: phase, rows: 6, rowHeight: 62, emptyTitle: "No agents yet", emptyDetail: "Tell Dadi what you need. It lands with the agent who owns it, and its thread opens.", emptyTop: 96)
                } else if days.isEmpty {
                    Text(query.isEmpty ? "No agent is \(filter.rawValue.lowercased())." : "No agent matches \u{201C}\(query)\u{201D}.")
                        .font(.subheadline)
                        .foregroundStyle(.inkMuted)
                        .padding(.vertical, Spacing.x4)
                        .padding(.horizontal, Spacing.x2)
                } else {
                    ForEach(days) { day in
                        VStack(alignment: .leading, spacing: Spacing.x2) {
                            Text(day.label)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.inkMuted)
                                .padding(.horizontal, Spacing.x1)
                                .padding(.top, Spacing.x1)
                            GlassEffectContainer(spacing: Spacing.x2) {
                                VStack(spacing: Spacing.x2) { ForEach(day.threads) { card($0) } }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x1)
            .padding(.bottom, Spacing.x4)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectHidden(true, for: .all)
        .scrollEdge(.top, size: ScrollEdge.listTop)
        .scrollEdge(.bottom, size: ScrollEdge.listBottom)
        .safeAreaInset(edge: .top, spacing: 0) {
            search
                .padding(.horizontal, Spacing.x4)
                .padding(.top, Spacing.x1)
                .padding(.bottom, Spacing.x2)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
        }
        .animation(Motion.settle, value: days.map(\.id))
        .animation(Motion.snap, value: filter)
    }

    private var search: some View {
        SearchField(prompt: "Search agents", text: $query)
            .padding(.leading, 60)
    }

    private var phase: LoadPhase { LoadPhase(loaded: !loading, error: error, isEmpty: threads.isEmpty) }

    private var days: [AgentGroups.Day] {
        AgentGroups.days(threads.filter { filter.keeps($0, state: running($0.agentId).state) }, matching: query)
    }

    private func card(_ thread: ThreadSummary) -> some View {
        let state = running(thread.agentId)
        return Button { open(thread.agentId) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: Spacing.x2) {
                    if state.state != .idle || state.mark(at: .now) != nil {
                        StateDot(state: state.state, mark: state.mark(at: .now))
                    }
                    Text(thread.agentName)
                        .font(.subheadline.weight(thread.unread > 0 ? .bold : .semibold))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    if let mark = state.mark(at: .now) {
                        Text(mark.word).font(.caption2.weight(.medium)).foregroundStyle(Color.lateInk)
                    }
                    Spacer(minLength: 6)
                    Text(AgentGroups.when(thread.lastAt))
                        .font(.caption2)
                        .foregroundStyle(thread.unread > 0 ? Color.sageText : .inkFaint)
                }
                HStack(alignment: .top, spacing: Spacing.x2) {
                    Text(AgentGroups.line(thread, running: state))
                        .font(.footnote)
                        .foregroundStyle(thread.unread > 0 ? Color.ink : .inkMuted)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if thread.unread > 0 {
                        UnreadBadge(count: thread.unread)
                    }
                }
            }
            .animation(Motion.settle, value: state.state)
            .animation(Motion.pop, value: thread.unread)
            .padding(.horizontal, Spacing.x4)
            .padding(.vertical, Spacing.x2)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.panel, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("agent-card")
        .contextMenu {
            Button { open(thread.agentId) } label: { Label("Open thread", systemImage: "bubble.left.and.text.bubble.right") }
            Button { details(thread.agentId) } label: { Label("Agent details", systemImage: "info.circle") }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }
}
