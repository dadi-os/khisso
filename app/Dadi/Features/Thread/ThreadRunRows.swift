import SwiftUI

/// Runs as rows of a thread: each a compact glass button centred between the messages, a lightning bolt then "Worked for 3m ·
/// 6 tool calls · 24k tokens" (yield left out of the calls once the run is read) with a chevron that turns when it is open; while it runs, the working mark and "Working for 40s" ticking each
/// second; a failed one in the late tone. Runs between two messages stack as one tight group, and the buttons carry no time.
/// A long press lists what the run used (model calls, input, output, cache read and written). Opening eases its height and
/// fades in the run's thinking, tool calls and words in time order on the messages' leading edge, with the whole live thought
/// while it runs. Ordinary rows with no insertion transition, so the lazy list and its scrolling stay as they are.
struct ThreadRunRows: View {
    @Environment(AgentsStore.self) private var agents
    @ReducedMotion private var reduced
    let model: ThreadRuns
    let runs: [RunSummary]
    /// Opens the sheet of an agent a run names.
    let selectAgent: (String) -> Void
    /// Called as a run eases open or closed, with how long it takes, so the list leaves its scroll position alone meanwhile.
    let resizing: (TimeInterval) -> Void
    /// Brings an opened run's block (its frame in the thread's scroll view) into view when it reaches below the fold.
    let reveal: (CGRect) -> Void

    /// How long a run takes to open or close.
    private static let opening: TimeInterval = 0.25

    var body: some View {
        ForEach(runs) { run in
            let open = model.open.contains(run.id)
            VStack(alignment: .leading, spacing: Spacing.x3) {
                Button { toggle(run) } label: { line(run, open: open) }
                    .buttonStyle(.glass)
                    .contentShape(.rect.inset(by: -4))
                    .frame(maxWidth: .infinity)
                    .contextMenu { usage(run.usage) }
                    .accessibilityValue(open ? "Expanded" : "Collapsed")
                    .accessibilityHint("Shows what the agent did")
                    .accessibilityIdentifier("thread-run")
                if open {
                    let detail = model.details[run.id]
                    RunBody(run: detail?.run ?? run, entries: detail?.entries, error: model.detailErrors[run.id], names: agents.agents.mapValues(\.name), thought: thought(run), selectAgent: selectAgent) {
                        Task { await model.read(run.id, agentId: run.agentId, agents: agents) }
                    }
                    .equatable()
                    .transition(.opacity)
                }
            }
            .padding(.top, run.id == runs.first?.id ? ThreadSpacing.gap : ThreadSpacing.runs)
            .clipped()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { frame in
                if open { model.frames[run.id] = frame }
            }
            .transition(.identity)
        }
    }

    /// Opens or closes a run in one bounded transaction (its height eases over a quarter second and its entries fade, at once
    /// under Reduce Motion), holding the list's scroll position meanwhile; on opening it reads the run, then, once it has laid
    /// out, brings it into view if it reaches below the fold.
    private func toggle(_ run: RunSummary) {
        let opened: Bool
        if reduced {
            opened = model.flip(run)
        } else {
            resizing(Self.opening + 0.1)
            opened = withAnimation(.easeInOut(duration: Self.opening)) { model.flip(run) }
        }
        guard opened else { return }
        Task {
            await model.readOpened(run, agents: agents)
            try? await Task.sleep(for: .seconds(Self.opening + 0.12))
            if model.open.contains(run.id), let frame = model.frames[run.id] { reveal(frame) }
        }
    }

    @ViewBuilder
    private func line(_ run: RunSummary, open: Bool) -> some View {
        if run.endedAt == nil {
            TimelineView(.periodic(from: .now, by: 1)) { context in label(run, open: open, now: context.date) }
        } else {
            label(run, open: open, now: .now)
        }
    }

    private func label(_ run: RunSummary, open: Bool, now: Date) -> some View {
        HStack(spacing: Spacing.x2) {
            if run.endedAt == nil {
                ProcessingMark(scale: 0.7)
            } else {
                Image(systemName: "bolt.fill").font(.caption2).foregroundStyle(run.outcome == .failed ? Color.lateInk : .sage)
            }
            Text(RunFormat.label(run, now: now, entries: model.details[run.id]?.entries))
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .rotationEffect(.degrees(open ? 90 : 0))
        }
        .foregroundStyle(run.outcome == .failed ? Color.lateInk : .inkMuted)
        .padding(.vertical, Spacing.x1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RunFormat.spoken(run, now: now, entries: model.details[run.id]?.entries))
    }

    /// What the run used, for the button's long-press menu.
    @ViewBuilder
    private func usage(_ usage: RunUsage) -> some View {
        Text("\(usage.calls) model \(usage.calls == 1 ? "call" : "calls")")
        Text("Input \(RunFormat.tokens(usage.inputTokens)) · Output \(RunFormat.tokens(usage.outputTokens))")
        Text("Cache read \(RunFormat.tokens(usage.cacheRead)) · written \(RunFormat.tokens(usage.cacheWrite))")
    }

    /// The agent's live thought, while it belongs to this run.
    private func thought(_ run: RunSummary) -> HeldThought? {
        agents.thoughts[run.agentId].flatMap { $0.runId == run.id ? $0 : nil }
    }
}

