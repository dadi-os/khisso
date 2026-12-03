import SwiftUI

/// The entries of an open work block, oldest to newest, as flat rows on one leading edge: each model turn's words and
/// tool-call rows, what reached the agent that is not a thread message (another agent's message, a reminder firing, Hath's
/// notice) as a quiet row naming who sent it, and where its work stopped on an error. A finished block's thinking is at the
/// thread's root (ThoughtRow), so here only the live pill (`thinking`) shows each turn's "Thought for 12s" row. No clock
/// column: the pill says how long it took.
struct WorkEntryList: View {
    /// The agent whose work it is; a truncated result is fetched under its id.
    let agentId: String
    /// The block the entries belong to, which keys their parsed text.
    let workId: String
    /// The entries, oldest first.
    let entries: [WorkEntry]
    /// Draws each turn's thinking as a collapsed row (the live pill, where the thread's root does not hold it yet).
    var thinking = false

    /// When each entry's step began: the time of the entry before it.
    private var started: [Int: Date] {
        Dictionary(uniqueKeysWithValues: zip(entries.dropFirst().map(\.ord), entries.map(\.at)))
    }

    var body: some View {
        let started = started
        VStack(alignment: .leading, spacing: Spacing.x3) {
            ForEach(entries) { entry in
                Group {
                    switch entry {
                    case .turn(let turn):
                        TurnBlock(agentId: agentId, key: "\(workId)/\(turn.ord)", turn: turn, startedAt: started[turn.ord], thinking: thinking)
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
        .animation(.easeOut(duration: 0.25), value: entries.count)
    }
}

/// One model turn on the entries' leading edge, in the order it happened: its thinking as one collapsed row when the turn is
/// in the live pill ("Thought for 12s", opened to read it all), what it said, then a row per tool call (several when it called
/// them at once).
private struct TurnBlock: View {
    let agentId: String
    /// What the turn's parsed text is kept under.
    let key: String
    let turn: WorkTurn
    /// When its step began (the entry before it), for how long it thought.
    let startedAt: Date?
    let thinking: Bool

    @State private var thinkingOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            if thinking, let thought = turn.thinking {
                let label = WorkFormat.thoughtFor(startedAt, turn.at)
                SheetDisclosure(open: thinkingOpen, toggle: { thinkingOpen.toggle() }, compact: true) {
                    Text(label).font(.caption.weight(.semibold)).foregroundStyle(.ink)
                        .accessibilityLabel(WorkFormat.thoughtFor(startedAt, turn.at, spoken: true))
                } content: {
                    Text(thought).font(.caption).foregroundStyle(.inkMuted).textSelection(.enabled)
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

/// Something that reached the agent while it worked, quieter than the agent's own words: a row naming who sent it ("Planner",
/// "Reminder", "Hath's notice") with the opening of what it said, which opens to all of it in the quiet ink, so another
/// agent's long draft never reads as this agent's words or its reply to Ankur.
private struct ArrivalRow: View {
    let message: DurableMessage

    @Environment(AgentsStore.self) private var agents
    @State private var open = false

    var body: some View {
        let from = WorkFormat.arrival(message) { agents.agents[$0]?.name ?? $0 }
        SheetDisclosure(open: open, toggle: { open.toggle() }, compact: true) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                Image(systemName: "tray.and.arrow.down").font(.caption2).foregroundStyle(.inkFaint).accessibilityHidden(true)
                Text(from).font(.caption.weight(.semibold)).foregroundStyle(.inkMuted)
                if !open {
                    Text(Agent.preview(message.content)).font(.caption).foregroundStyle(.inkFaint).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Message from \(from)")
        } content: {
            Text(message.content)
                .font(.caption)
                .foregroundStyle(.inkMuted)
                .textSelection(.enabled)
                .padding(.leading, Spacing.x2)
                .overlay(alignment: .leading) { Rectangle().fill(Color.rule).frame(width: 2) }
        }
    }
}
