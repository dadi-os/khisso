import SwiftUI

/// The entries of an open work block, oldest to newest, as simple rows on one leading edge: each model turn as its "Thought
/// for Ns" row, what it said and its tool-call rows. What else reached the agent (another agent's message, a reminder firing,
/// Hath's notice) is read but not shown. No clock column: the block's button says how long it took.
struct WorkEntryList: View {
    /// The agent whose work it is; a truncated result is fetched under its id.
    let agentId: String
    /// The block the entries belong to, which keys their parsed text.
    let workId: String
    /// The entries, oldest first.
    let entries: [WorkEntry]

    /// When each entry's step began: the time of the entry before it.
    private var started: [Int: Date] {
        Dictionary(uniqueKeysWithValues: zip(entries.dropFirst().map(\.ord), entries.map(\.at)))
    }

    var body: some View {
        let started = started
        VStack(alignment: .leading, spacing: Spacing.x3) {
            ForEach(entries) { entry in
                if case .turn(let turn) = entry {
                    TurnBlock(agentId: agentId, key: "\(workId)/\(turn.ord)", turn: turn, startedAt: started[turn.ord])
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeOut(duration: 0.25), value: entries.count)
    }
}

/// One model turn on the entries' leading edge, in the order it happened: its thinking as one collapsed row ("Thought for
/// 12s", opened to read it all), what it said, then a row per tool call (several when it called them at once).
private struct TurnBlock: View {
    let agentId: String
    /// What the turn's parsed text is kept under.
    let key: String
    let turn: WorkTurn
    /// When its step began (the entry before it), for how long it thought.
    let startedAt: Date?

    @State private var thinkingOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            if let thinking = turn.thinking {
                let label = WorkFormat.thoughtFor(startedAt, turn.at)
                SheetDisclosure(open: thinkingOpen, toggle: { thinkingOpen.toggle() }, compact: true) {
                    Text(label).font(.caption.weight(.semibold)).foregroundStyle(.ink)
                        .accessibilityLabel(WorkFormat.thoughtFor(startedAt, turn.at, spoken: true))
                } content: {
                    Text(thinking).font(.caption).foregroundStyle(.inkMuted).textSelection(.enabled)
                }
            }
            if let text = turn.text {
                AgentProse(key: key, source: text)
            }
            ForEach(turn.calls) { call in
                WorkCallRow(agentId: agentId, call: call)
            }
        }
    }
}
