import SwiftUI

/// What an open run shows: its entries once read, a still placeholder shaped like them while they load, or why they could not
/// be read with Try again. Equatable on what it draws, so the thread's live updates and other runs opening do not rebuild
/// entries that have not changed.
struct RunBody: View, Equatable {
    let run: RunSummary
    /// The run's entries once read; nil until then.
    let entries: [RunEntry]?
    /// Why the run could not be read, when it could not.
    let error: String?
    /// Agents' names by id.
    let names: [String: String]
    /// All of the run's step in flight's thinking seen so far while it runs; shown at the end until its turn is written.
    var thought: HeldThought?
    /// Opens the sheet of an agent a message names.
    let selectAgent: (String) -> Void
    /// Reads the run's entries again.
    let retry: () -> Void

    /// Equal when what it draws is equal; the callbacks are left out, as they do not change what it draws.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.run == rhs.run && lhs.entries == rhs.entries && lhs.error == rhs.error && lhs.names == rhs.names && lhs.thought == rhs.thought
    }

    /// The live thought, while its step has not been written as a turn yet.
    private var thinking: HeldThought? {
        guard let thought, let entries else { return nil }
        let turns = entries.filter { if case .turn = $0 { true } else { false } }.count
        return thought.step > turns ? thought : nil
    }

    var body: some View {
        if let error, entries == nil {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                ProblemLabel("Could not read this run: \(error)")
                Button("Try again", action: retry).buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(.sageDeep).frame(minHeight: 44)
            }
        } else if let entries {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                if run.activityTrimmed { Text("Details expired").font(.footnote).foregroundStyle(.inkMuted) }
                if entries.isEmpty {
                    Text(run.activityTrimmed ? "No messages were kept." : "Nothing recorded yet.").font(.footnote).foregroundStyle(.inkMuted)
                } else {
                    RunEntryList(agentId: run.agentId, runId: run.id, entries: entries, names: names, selectAgent: selectAgent)
                }
                LiveThinking(thought: thinking)
            }
        } else {
            RunSkeleton(blocks: min(4, max(1, run.counts.toolCalls + run.counts.messagesReceived + run.counts.messagesSent)))
        }
    }
}
