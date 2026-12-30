import SwiftUI

/// The entries of an open work block, oldest to newest, as flat rows on one leading edge: each model turn's thought, words
/// and tool-call rows (thoughts inline, in order, never folded into a group), what reached the agent that is not a thread
/// message (another agent's message, a reminder firing, one of Hath's reports) as a quiet arrival row, and where its work stopped on
/// an error. What started the block is the thread's line above its pill (WorkWake), not a row. No clock column:
/// the pill says how long it took.
struct WorkEntryList: View {
    /// The agent whose work it is; a truncated result is fetched under its id.
    let agentId: String
    /// The block the entries belong to, which keys their parsed text.
    let workId: String
    /// The entries, oldest first.
    let entries: [WorkEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            ForEach(entries.filter { !Self.startingReminder($0) }) { entry in
                Group {
                    switch entry {
                    case .turn(let turn):
                        TurnBlock(agentId: agentId, key: "\(workId)/\(turn.ord)", turn: turn)
                    case .arrival(let arrival):
                        ArrivalRow(message: arrival.message)
                    case .failure:
                        Label("Work stopped on an error", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.lateInk)
                    }
                }
                .transition(.opacity)
            }
        }
        .dadiAnimation(Motion.eased(0.2), value: entries.count)
    }

    /// What `block`'s turns said, to parse before the block is opened.
    static func texts(_ block: WorkBlock) -> [MessageCache.Entry] {
        block.entries.compactMap { entry in
            guard case .turn(let turn) = entry, let text = turn.text else { return nil }
            return MessageCache.Entry(key: "\(block.id)/\(turn.ord)", source: text)
        }
    }

    /// The reminder firing that started the block, drawn above its pill instead.
    private static func startingReminder(_ entry: WorkEntry) -> Bool {
        if case .arrival(let arrival) = entry { arrival.ord == 0 && arrival.message.kind == .reminder } else { false }
    }
}

/// One model turn on the entries' leading edge, in the order it happened: its thought (ThoughtRow), what it said, then a row
/// per tool call (several when it called them at once).
private struct TurnBlock: View {
    let agentId: String
    /// What the turn's parsed text is kept under.
    let key: String
    let turn: WorkTurn

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            if let thought = turn.thinking, !ThoughtRow.tidy(thought).isEmpty {
                ThoughtRow(text: thought)
            }
            if let text = turn.text {
                MessageText(blocks: MessageCache.shared.parsed(key, text), compact: true)
            }
            ForEach(turn.calls) { call in
                WorkCallRow(agentId: agentId, call: call)
            }
        }
    }
}

/// Something that reached the agent while it worked, in order with the thoughts and calls around it and quieter than the
/// agent's own words: who sent it ("Planner sent a message", "Reminder", "Helper reported") over a faint excerpt cut to three
/// lines with Read more (ThoughtRow, quiet), so another agent's long draft never reads as this agent's words or its reply.
private struct ArrivalRow: View {
    let message: DurableMessage

    @Environment(AgentsStore.self) private var agents

    var body: some View {
        let from = WorkFormat.arrival(message) { agents.agents[$0]?.name ?? $0 }
        VStack(alignment: .leading, spacing: Spacing.x1) {
            Text(from)
                .font(.caption)
                .foregroundStyle(message.kind == .failure ? WorkFormat.failureTint : .inkFaint)
            ThoughtRow(text: message.content, quiet: true)
        }
        .accessibilityElement(children: .contain)
    }
}
