import SwiftUI

/// A finished block of the agent's work between two messages of its thread (or before the first), as Hath groups it, drawn
/// as the status pill it was while it ran (StatusPill): what it thought in time order at the thread's root (ThoughtRow), then
/// the pill centred under it, "Worked for 3m · 6 tool calls · 24k tokens" (Hath's active time, gaps left out; tool calls
/// without `yield`; every token its calls moved) or "Failed after 40s" in the late tone. A tap grows the pill out to the sides
/// and down into everything the block did, which came with the page, so it opens at once; holding it lists its usage. The
/// running block is not drawn here: the live pill above the composer carries it, and when it stops that pill lands here
/// (`flight`). A block whose earlier entries are on a page not read yet holds back its thoughts while the thread reads that
/// page, so it never looks cut off.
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

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            if earlier == nil {
                ForEach(block.thoughts, id: \.ord) { ThoughtRow(text: $0.text) }
            }
            StatusPill(kind: block.failed ? .failed : .worked, label: WorkFormat.worked(block), quiet: WorkFormat.facts(block),
                       spoken: WorkFormat.spoken(block), open: open, holdTitle: usage.title, hold: usage.lines, toggle: toggle, identifier: "thread-work") {
                WorkBody(block: block, agentId: agentId, earlier: earlier).equatable()
            }
            .matchedGeometryEffect(id: Self.flightId(block.id), in: flight)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, ThreadSpacing.gap)
    }

    /// The usage the pill's hold menu lists, as lines of detail.
    private var usage: (title: String, lines: [[HoldItem]]) {
        let usage = WorkFormat.usage(block)
        return (usage.title, usage.lines.map { $0.map { HoldItem(title: $0) } })
    }

    /// The matched-geometry id the live pill carrying `blockId` and the block's own pill share, so it lands where it was.
    static func flightId(_ blockId: String) -> String { "pill-\(blockId)" }
}
