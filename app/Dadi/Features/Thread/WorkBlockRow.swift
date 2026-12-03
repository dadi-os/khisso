import SwiftUI

/// A finished block of the agent's work between two messages of its thread (or before the first), as Hath groups it, drawn
/// as the status pill it was while it ran (StatusPill), centred: "Worked for 3m · 6 tool calls · 24k tokens" (Hath's active
/// time, gaps left out; tool calls without `yield`; every token its calls moved) or "Failed after 40s" in the late tone. What
/// it thought lives inside it, never at the thread's root. A reminder that started it is a one-line marker above the pill
/// with the reminder's title; another agent or Hath that woke it is a faint "Woken by" line under it (WorkWake). A tap grows
/// the pill out to the sides and down into everything the block did, which came with the page, so it opens at once; holding
/// it lists its usage. The running block is not drawn here: the live pill above the composer carries it, and when it stops
/// that pill lands here (`flight`).
struct WorkBlockRow: View {
    let agentId: String
    let block: WorkBlock
    /// True while Ankur has it open; held by the thread by the block's id.
    let open: Bool
    /// Opens or shuts it.
    let toggle: () -> Void
    /// Where its earlier entries stand while they are on a page not read yet; nil once it is whole.
    var earlier: WorkBody.Earlier?
    /// The namespace the live pill flies in, so the block lands from where the pill was.
    let flight: Namespace.ID

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    var body: some View {
        let wake = wake
        VStack(spacing: Spacing.x1) {
            if let marker = wake?.marker {
                Text(marker).font(.caption).foregroundStyle(.inkFaint).lineLimit(1)
                    .accessibilityLabel("Reminder: \(marker)")
            }
            StatusPill(kind: block.failed ? .failed : .worked, label: WorkFormat.worked(block), quiet: WorkFormat.facts(block),
                       spoken: WorkFormat.spoken(block), open: open, holdTitle: usage.title, hold: usage.lines, toggle: toggle, identifier: "thread-work") {
                WorkBody(block: block, agentId: agentId, earlier: earlier).equatable()
            }
            .matchedGeometryEffect(id: Self.flightId(block.id), in: flight)
            .frame(maxWidth: .infinity)
            if let line = wake?.line(name: { agents.agents[$0]?.name ?? $0 }) {
                Text(line).font(.caption2).foregroundStyle(.inkFaint).lineLimit(1)
            }
        }
        .padding(.top, ThreadSpacing.gap)
    }

    /// What woke it, when Ankur's message did not; unknown while its first entries are on a page not read yet.
    private var wake: WorkWake? {
        guard earlier == nil else { return nil }
        let after = block.after.flatMap { seq in threads.history[agentId]?.messages.shown.first { $0.seq == seq } }
        return WorkWake.of(block, afterAnkur: after?.fromUser == true)
    }

    /// The usage the pill's hold menu lists, as lines of detail.
    private var usage: (title: String, lines: [[HoldItem]]) {
        let usage = WorkFormat.usage(block)
        return (usage.title, usage.lines.map { $0.map { HoldItem(title: $0) } })
    }

    /// The matched-geometry id the live pill carrying `blockId` and the block's own pill share, so it lands where it was.
    static func flightId(_ blockId: String) -> String { "pill-\(blockId)" }
}
