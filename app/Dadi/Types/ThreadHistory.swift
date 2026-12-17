import Foundation

/// ThreadHistory is what the app holds of one agent's thread: every page of GET /agents/:id/thread read so far, merged by key
/// in the thread's own order (hath docs/thread-api.md, Holding pages), and the cursor of the page before the oldest held.
struct ThreadHistory: Sendable, Equatable {
    /// Every item held, oldest first.
    private(set) var items: [ThreadItem]
    /// The cursor of the page before the oldest held; nil once the oldest page is held.
    private(set) var nextBefore: String?

    init(_ page: ThreadPage) {
        items = page.items
        nextBefore = page.nextBefore
    }

    /// What is held after the newest page is read again: the page merged in by key, keeping the older pages and their cursor;
    /// or, when the page lacks the newest unit held (more happened than one page holds), only the page and its cursor.
    static func newest(_ page: ThreadPage, over held: ThreadHistory?) -> ThreadHistory {
        guard let held, !held.items.isEmpty, held.holdsNewest(of: page) else { return ThreadHistory(page) }
        var next = held
        next.items = merge(held.items, page.items, newest: true)
        return next
    }

    /// What is held after the page before the oldest is read: it merged in by key (a block that spans pages gains its older
    /// entries) and its cursor taken.
    func older(_ page: ThreadPage) -> ThreadHistory {
        var next = self
        next.items = Self.merge(items, page.items, newest: false)
        next.nextBefore = page.nextBefore
        return next
    }

    /// The thread messages held, oldest first.
    var messages: [DurableMessage] {
        items.compactMap { if case .message(let message) = $0 { message } else { nil } }
    }

    /// The block the agent works in now, if held.
    var running: WorkBlock? {
        items.lazy.compactMap { if case .work(let block) = $0, block.running { block } else { nil } }.first
    }

    /// The block the live pill carries: the running one, else the newest item when it is a block and the agent waits, or still
    /// works and the pill already held it (`held`), so working and waiting are one pill with one body and a block is drawn
    /// in the thread only once the pill lets it go: when the agent rests or something newer follows it.
    func carried(state: AgentState, held: String?) -> WorkBlock? {
        if let running { return running }
        guard case .work(let newest)? = items.last else { return nil }
        return state == .waiting || (state == .working && held == newest.id) ? newest : nil
    }

    /// Whether `block` has entries on an older page not read yet: its oldest held entry is not its first.
    func isPartial(_ block: WorkBlock) -> Bool {
        nextBefore != nil && (block.entries.first?.ord ?? 0) > 0
    }

    /// The oldest item held is a block missing its earlier entries, so it would look cut off until the page before is read.
    var opensCutOff: Bool {
        guard case .work(let block)? = items.first else { return false }
        return isPartial(block)
    }

    /// Whether `page` holds the newest unit held: its newest message, or its newest entry (the same block, with entries from at
    /// or before that `ord`). A newest held block with no entries counts as held.
    private func holdsNewest(of page: ThreadPage) -> Bool {
        for item in items.reversed() {
            switch item {
            case .message(let message):
                return page.items.contains { if case .message(let other) = $0 { other.seq == message.seq } else { false } }
            case .work(let block):
                guard let last = block.entries.last else { continue }
                return page.items.contains { if case .work(let other) = $0 { other.id == block.id && (other.entries.first?.ord).map { $0 <= last.ord } == true } else { false } }
            }
        }
        return true
    }

    /// `incoming` merged into `held` by key, in the thread's order.
    private static func merge(_ held: [ThreadItem], _ incoming: [ThreadItem], newest: Bool) -> [ThreadItem] {
        var byKey = Dictionary(held.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for item in incoming {
            if case .work(let next) = item, case .work(let was)? = byKey[item.id] {
                byKey[item.id] = .work(merge(was, next, newest: newest))
            } else {
                byKey[item.id] = item
            }
        }
        return byKey.values.sorted { $0.place < $1.place }
    }

    /// A held block with a page's copy of it: the summary and, on the newest page, the call in flight replace the held ones; the
    /// newest page's entries replace the held ones from its lowest `ord` on (a late row can shift the newest ords), an older
    /// page's only add the ords not held.
    private static func merge(_ held: WorkBlock, _ next: WorkBlock, newest: Bool) -> WorkBlock {
        var block = next
        block.inFlight = newest ? next.inFlight : held.inFlight
        guard let lowest = next.entries.first?.ord else {
            block.entries = held.entries
            return block
        }
        if newest {
            block.entries = held.entries.filter { $0.ord < lowest } + next.entries
        } else {
            let have = Set(held.entries.map(\.ord))
            block.entries = (next.entries.filter { !have.contains($0.ord) } + held.entries).sorted { $0.ord < $1.ord }
        }
        return block
    }
}
