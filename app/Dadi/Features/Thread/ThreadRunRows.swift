import SwiftUI

/// Runs as rows of a thread: one quiet line each, "Worked for 3m" ("Failed after 3m" in the late colour, "Working for 40s"
/// ticking each second while it runs), with how many tools it called, that opens in place on the run's thinking,
/// tool calls and words, in time order, with the whole live thought while it runs. Ordinary rows with no insertion transition, so the lazy list and its scrolling stay as they are.
struct ThreadRunRows: View {
    @Environment(AgentsStore.self) private var agents
    let model: ThreadRuns
    let runs: [RunSummary]
    /// Opens the sheet of an agent a run names.
    let selectAgent: (String) -> Void

    var body: some View {
        ForEach(runs) { run in
            VStack(alignment: .leading, spacing: Spacing.x3) {
                Button { Task { await model.toggle(run, agents: agents) } } label: { line(run) }
                    .buttonStyle(.plain)
                    .accessibilityValue(model.open.contains(run.id) ? "Open" : "Closed")
                    .accessibilityHint("Shows what the agent did")
                    .accessibilityIdentifier("thread-run")
                if model.open.contains(run.id) {
                    let detail = model.details[run.id]
                    RunBody(run: detail?.run ?? run, entries: detail?.entries, error: model.detailErrors[run.id], names: agents.agents.mapValues(\.name), thought: thought(run), selectAgent: selectAgent) {
                        Task { await model.read(run.id, agentId: run.agentId, agents: agents) }
                    }
                    .equatable()
                }
            }
            .padding(.top, run.id == runs.first?.id ? ThreadSpacing.gap : ThreadSpacing.runs)
            .transition(.identity)
        }
    }

    @ViewBuilder
    private func line(_ run: RunSummary) -> some View {
        if run.endedAt == nil {
            TimelineView(.periodic(from: .now, by: 1)) { context in words(run, now: context.date) }
        } else {
            words(run, now: .now)
        }
    }

    private func words(_ run: RunSummary, now: Date) -> some View {
        let words = RunFormat.worked(run, now: now)
        return Text(words)
            .font(.subtext)
            .foregroundStyle(run.outcome == .failed ? Color.lateInk : .inkMuted)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityLabel(RelativeAge.spoken(words))
    }

    /// The agent's live thought, while it belongs to this run.
    private func thought(_ run: RunSummary) -> HeldThought? {
        agents.thoughts[run.agentId].flatMap { $0.runId == run.id ? $0 : nil }
    }
}
