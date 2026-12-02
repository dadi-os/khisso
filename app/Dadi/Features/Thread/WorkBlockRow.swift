import SwiftUI

/// The agent's work between two messages of its thread (or before the first, or after the newest) as one compact glass button
/// centred in the gap: a lightning bolt, then "Worked for 3m · 6 tool calls · 24k tokens" (the time it spent working, gaps
/// left out; tool calls without `yield`; every token its calls moved) and a chevron that turns when it is open. While the agent
/// works in it, the working mark and "Working for 40s" ticking each second; when its latest stretch failed, the late tone.
/// A long press lists its usage. Opening eases its height and fades in its thinking, tool calls and words in time order on
/// the messages' leading edge (its newest page, earlier ones on request), with the live thought while the agent works in it;
/// once laid out, it comes into view if it reaches below the fold. An ordinary row with no insertion transition, so the lazy
/// list and its scrolling stay as they are.
struct WorkBlockRow: View {
    @Environment(AgentsStore.self) private var agents
    @ReducedMotion private var reduced
    let model: ThreadWork
    let agentId: String
    /// The block to draw; nothing is drawn when there is none.
    let block: WorkBlock?
    /// Called as the block eases open or closed, with how long it takes, so the list leaves its scroll position alone meanwhile.
    let resizing: (TimeInterval) -> Void
    /// Brings an opened block (its frame in the thread's scroll view) into view when it reaches below the fold.
    let reveal: (CGRect) -> Void

    /// How long a block takes to open or close.
    private static let opening: TimeInterval = 0.25

    var body: some View {
        if let block {
            let open = model.open.contains(block.id)
            VStack(alignment: .leading, spacing: Spacing.x3) {
                Button { toggle(block) } label: { line(block, open: open) }
                    .buttonStyle(.glass)
                    .contentShape(.rect.inset(by: -4))
                    .frame(maxWidth: .infinity)
                    .contextMenu { usage(block.usage) }
                    .accessibilityValue(open ? "Expanded" : "Collapsed")
                    .accessibilityHint("Shows what the agent did")
                    .accessibilityIdentifier("thread-work")
                if open {
                    WorkBody(block: block, agentId: agentId, entries: model.entries[block.id], hasEarlier: model.earlier[block.id] != nil, error: model.workErrors[block.id], thought: agents.thoughts[agentId]) {
                        Task { await model.read(block.id, agentId: agentId, agents: agents) }
                    } loadEarlier: {
                        Task { await model.read(block.id, agentId: agentId, agents: agents, earlier: true) }
                    }
                    .equatable()
                    .transition(.opacity)
                }
            }
            .padding(.top, ThreadSpacing.gap)
            .clipped()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { frame in
                if open { model.frames[block.id] = frame }
            }
            .transition(.identity)
        }
    }

    /// Opens or closes the block in one bounded transaction (its height eases over a quarter second and its entries fade, at
    /// once under Reduce Motion), holding the list's scroll position meanwhile; on opening it reads the block's newest entries,
    /// then, once laid out, brings it into view if it reaches below the fold.
    private func toggle(_ block: WorkBlock) {
        let opened: Bool
        if reduced {
            opened = model.flip(block.id)
        } else {
            resizing(Self.opening + 0.1)
            opened = withAnimation(.easeInOut(duration: Self.opening)) { model.flip(block.id) }
        }
        guard opened else { return }
        Task {
            await model.read(block.id, agentId: agentId, agents: agents)
            try? await Task.sleep(for: .seconds(Self.opening + 0.12))
            if model.open.contains(block.id), let frame = model.frames[block.id] { reveal(frame) }
        }
    }

    @ViewBuilder
    private func line(_ block: WorkBlock, open: Bool) -> some View {
        let readAt = model.readAt[block.id] ?? .now
        if block.running {
            TimelineView(.periodic(from: .now, by: 1)) { context in label(block, open: open, seconds: WorkFormat.seconds(block, readAt: readAt, now: context.date)) }
        } else {
            label(block, open: open, seconds: WorkFormat.seconds(block, readAt: readAt, now: .now))
        }
    }

    private func label(_ block: WorkBlock, open: Bool, seconds: TimeInterval) -> some View {
        HStack(spacing: Spacing.x2) {
            if block.running {
                ProcessingMark(scale: 0.7)
            } else {
                Image(systemName: "bolt.fill").font(.caption2).foregroundStyle(block.failed ? Color.lateInk : .sage)
            }
            Text(WorkFormat.label(block, seconds: seconds))
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .rotationEffect(.degrees(open ? 90 : 0))
        }
        .foregroundStyle(block.failed ? Color.lateInk : .inkMuted)
        .padding(.vertical, Spacing.x1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WorkFormat.spoken(block, seconds: seconds))
    }

    /// What the block used, for the button's long-press menu.
    @ViewBuilder
    private func usage(_ usage: WorkUsage) -> some View {
        Text("\(usage.calls) model \(usage.calls == 1 ? "call" : "calls")")
        Text("Input \(WorkFormat.tokens(usage.inputTokens)) · Output \(WorkFormat.tokens(usage.outputTokens))")
        Text("Cache read \(WorkFormat.tokens(usage.cacheRead)) · written \(WorkFormat.tokens(usage.cacheWrite))")
    }
}
