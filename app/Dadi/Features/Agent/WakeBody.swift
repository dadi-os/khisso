import SwiftUI

/// What an open wake shows: its entries once read, a still placeholder shaped like them while they load, or why they could not
/// be read with Try again. Equatable on what it draws, so the timeline's minute clock and other wakes opening do not rebuild
/// entries that have not changed.
struct WakeBody: View, Equatable {
    let wake: WakeSummary
    /// The wake's entries once read; nil until then.
    let entries: [WakeEntry]?
    /// Why the wake could not be read, when it could not.
    let error: String?
    /// Agents' names by id.
    let names: [String: String]
    /// What the wake's step in flight is thinking while it runs; shown at the end until its turn is written.
    var thought: WakeThought?
    /// Opens the sheet of an agent a message names.
    let selectAgent: (String) -> Void
    /// Reads the wake's entries again.
    let retry: () -> Void

    /// Equal when what it draws is equal; the callbacks are left out, as they do not change what it draws.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.wake == rhs.wake && lhs.entries == rhs.entries && lhs.error == rhs.error && lhs.names == rhs.names && lhs.thought == rhs.thought
    }

    /// The live thought, while its step has not been written as a turn yet.
    private var thinking: WakeThought? {
        guard let thought, let entries else { return nil }
        let turns = entries.filter { if case .turn = $0 { true } else { false } }.count
        return thought.step > turns ? thought : nil
    }

    var body: some View {
        if let error, entries == nil {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                ProblemLabel("Could not read this wake: \(error)")
                Button("Try again", action: retry).buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(.sageDeep).frame(minHeight: 44)
            }
        } else if let entries {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                if wake.activityTrimmed { Text("Details expired").font(.footnote).foregroundStyle(.inkMuted) }
                if entries.isEmpty {
                    Text(wake.activityTrimmed ? "No messages were kept." : "Nothing recorded yet.").font(.footnote).foregroundStyle(.inkMuted)
                } else {
                    WakeEntryList(agentId: wake.agentId, wakeId: wake.id, entries: entries, names: names, selectAgent: selectAgent)
                }
                if let thinking { LiveThinking(text: thinking.text) }
            }
        } else {
            WakeSkeleton(blocks: min(4, max(1, wake.counts.toolCalls + wake.counts.messagesReceived + wake.counts.messagesSent)))
        }
    }
}
