import SwiftUI

/// What an open work block shows: its entries once read, oldest first, with Load earlier when Hath holds older ones; a still
/// placeholder shaped like them while they load; or why they could not be read, with Try again. While the agent works in it,
/// the live thought of the call in flight follows the entries. Equatable on what it draws, so the thread's live updates and
/// other blocks opening do not rebuild entries that have not changed.
struct WorkBody: View, Equatable {
    let block: WorkBlock
    let agentId: String
    /// The entries read so far, oldest first; nil until the first page is read.
    let entries: [WorkEntry]?
    /// True when older entries are left to read.
    let hasEarlier: Bool
    /// Why the block could not be read, when it could not.
    let error: String?
    /// The agent's model call in flight while it works in this block; shown after the entries.
    var thought: HeldThought?
    /// Reads the block's newest entries again.
    let retry: () -> Void
    /// Reads the page of entries before the oldest held.
    let loadEarlier: () -> Void

    /// Equal when what it draws is equal; the callbacks are left out, as they do not change what it draws.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.block == rhs.block && lhs.entries == rhs.entries && lhs.hasEarlier == rhs.hasEarlier && lhs.error == rhs.error && lhs.thought == rhs.thought
    }

    var body: some View {
        if let error, entries == nil {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                ProblemLabel("Could not read this work: \(error)")
                Button("Try again", action: retry).buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(.sageDeep).frame(minHeight: 44)
            }
        } else if let entries {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                if hasEarlier {
                    Button("Load earlier", action: loadEarlier).buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(.sageDeep).frame(minHeight: 44)
                }
                if entries.isEmpty && !block.running {
                    Text("Nothing recorded.").font(.footnote).foregroundStyle(.inkMuted)
                } else {
                    WorkEntryList(agentId: agentId, workId: block.id, entries: entries)
                }
                LiveThinking(thought: block.running ? thought : nil)
            }
        } else {
            WorkSkeleton(blocks: min(4, max(1, block.usage.calls)))
        }
    }
}
