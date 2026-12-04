import SwiftUI

/// What a status pill opens onto: everything its block's pages carried, its entries oldest first, and, in the live pill, the
/// model call in flight with all its thinking so far. A finished block opens in the thread and the running one in the live
/// pill; both draw this, thoughts inline between the calls. Equatable on what it draws, so the thread's live updates do not rebuild entries that have not changed.
struct WorkBody: View, Equatable {
    let block: WorkBlock
    let agentId: String
    /// True in the live pill: the thought in flight follows the entries.
    var live = false
    /// The agent's model call in flight while it works in this block.
    var thought: HeldThought?
    /// The block's earlier entries are on a page not read yet: shown as loading, or with why they could not be read.
    var earlier: Earlier?

    /// Where the block's earlier entries stand while they are on an unread page: being read, not read (after the pages the
    /// thread reads on its own, or after a failure), with `load` to read the next.
    struct Earlier: Equatable {
        /// The page is being read.
        let loading: Bool
        /// Why the last read failed, when it did.
        let error: String?
        /// Reads the page before.
        let load: () -> Void

        /// Equal on what it draws.
        nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.loading == rhs.loading && lhs.error == rhs.error }
    }

    /// Equal when what it draws is equal.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.block == rhs.block && lhs.live == rhs.live && lhs.thought == rhs.thought && lhs.earlier == rhs.earlier
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            if let earlier {
                if earlier.loading {
                    Label { Text("Loading earlier steps…") } icon: { ProgressView().controlSize(.mini) }
                        .font(.footnote).foregroundStyle(.inkMuted)
                } else {
                    Button(earlier.error.map { "Could not read earlier steps: \($0). Try again" } ?? "Show earlier steps", action: earlier.load)
                        .buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(earlier.error == nil ? Color.sageDeep : .lateInk).frame(minHeight: 44)
                }
            }
            if block.entries.isEmpty && thought == nil {
                Text(block.running ? "Starting…" : "Nothing recorded.").font(.footnote).foregroundStyle(.inkMuted)
            } else {
                WorkEntryList(agentId: agentId, workId: block.id, entries: block.entries)
            }
            if live { LiveThinking(thought: thought) }
            usage
        }
    }

    /// What the block's model calls moved, quietly at the end: the tokens processed, then each part and the calls.
    private var usage: some View {
        let usage = WorkFormat.usage(block)
        return VStack(alignment: .leading, spacing: Spacing.x1) {
            Text(usage.title).font(.caption.weight(.medium)).foregroundStyle(.inkMuted)
            ForEach(usage.lines, id: \.self) { line in
                Text(line.joined(separator: " · ")).font(.caption2).foregroundStyle(.inkFaint)
            }
        }
        .monospacedDigit()
        .padding(.top, Spacing.x1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
