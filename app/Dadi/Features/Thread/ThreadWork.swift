import Foundation

/// ThreadWork is what a thread holds of its agent's work, as GET /agents/:id/thread groups it (hath docs/thread-api.md): the
/// work blocks of every page back to the thread's oldest message, by id ("work-<seq>" follows the message `seq`, "work-start"
/// comes before the first), the blocks Ankur opened and their entries from GET /agents/:id/work/:work_id, newest page first
/// with earlier pages on request. It reads the newest page again on every `work_changed`, and an open running block's entries
/// with it, which also sets the live thought from the block's `in_flight`. Reads overlap (a new event starts one before the
/// last returns), so only the newest read of the thread, and of each block, is kept.
@MainActor @Observable
final class ThreadWork {
    /// Thread messages one page of the thread holds (Hath's most).
    static let threadPage = 100
    /// Entries one page of a block holds.
    static let workPage = 100

    /// The work blocks read so far, by id.
    private(set) var blocks: [String: WorkBlock] = [:]
    /// When each block was read, for the time a running one has worked since.
    private(set) var readAt: [String: Date] = [:]
    /// Why the thread's work could not be read, when the last read failed.
    private(set) var problem: String?
    /// The blocks Ankur opened, by id.
    private(set) var open: Set<String> = []
    /// Each open block's entries read so far, oldest first, by block id.
    private(set) var entries: [String: [WorkEntry]] = [:]
    /// Where the page before each block's oldest held entry starts (an `ord`), by block id; absent when none is left.
    private(set) var earlier: [String: Int] = [:]
    /// Why a block's entries could not be read, by block id.
    private(set) var workErrors: [String: String] = [:]
    /// The closed blocks whose entries are being read so they open on them, by id.
    private(set) var reading: Set<String> = []
    /// Where each open block (its button and entries) sits in the thread's scroll view, by id, as last laid out; read only when
    /// a block opens, so writing it on every scroll frame redraws nothing.
    @ObservationIgnored var frames: [String: CGRect] = [:]

    /// The cursor to the thread page before the oldest read; nil before the first read or once the oldest page is read.
    private var older: String?
    /// Whether the oldest thread page has been read.
    private var reachedStart = false
    /// The seq of the oldest thread message the pages read so far hold.
    private var oldestSeq: Int?
    /// Counts the reads of the thread; a read whose number is no longer the newest drops its answer.
    private var threadReads = 0
    /// Counts the reads of each block's entries, by id, to the same end.
    private var workReads: [String: Int] = [:]

    /// Reads the newest page of the thread, then older pages until the blocks reach back to the message `since` (the oldest the
    /// thread shows), then the newest entries of each open block the agent works in.
    func load(agentId: String, since: Int?, agents: AgentsStore) async {
        guard let since else { return }
        threadReads += 1
        let ticket = threadReads
        do {
            let newest = try await agents.thread(agentId: agentId, limit: Self.threadPage)
            guard ticket == threadReads else { return }
            wasRunning = Set(blocks.values.filter(\.running).map(\.id))
            take(newest, at: .now)
            if older == nil && !reachedStart { older = newest.nextBefore; reachedStart = newest.nextBefore == nil }
            while let cursor = older, (oldestSeq ?? .max) > since {
                let page = try await agents.thread(agentId: agentId, limit: Self.threadPage, before: cursor)
                guard ticket == threadReads else { return }
                take(page, at: .now)
                older = page.nextBefore
                reachedStart = page.nextBefore == nil
            }
            problem = nil
        } catch is CancellationError {
            return
        } catch {
            if ticket == threadReads { problem = error.localizedDescription }
        }
        guard ticket == threadReads else { return }
        for id in open where blocks[id]?.running == true || entries[id] != nil && wasRunning.contains(id) {
            await read(id, agentId: agentId, agents: agents)
        }
    }

    /// The blocks that were running at the read before the newest, so the read that finds one stopped reads it once more.
    private var wasRunning: Set<String> = []

    /// Keeps a page's work blocks (as read at `time`) and how far back its messages reach.
    private func take(_ page: ThreadPage, at time: Date) {
        for item in page.items {
            switch item {
            case .work(let block):
                blocks[block.id] = block
                readAt[block.id] = time
            case .message(let message):
                oldestSeq = min(oldestSeq ?? message.seq, message.seq)
            }
        }
    }

    /// Opens the block `id` or closes it; true when it opened.
    func flip(_ id: String) -> Bool {
        guard open.remove(id) == nil else { return false }
        open.insert(id)
        return true
    }

    /// Reads a closed block's newest entries when none are held, so it opens on them rather than on a placeholder: true when it
    /// can open (its entries or why they could not be read are held), false while another tap is already reading it.
    func prepare(_ id: String, agentId: String, agents: AgentsStore) async -> Bool {
        if entries[id] != nil { return true }
        guard reading.insert(id).inserted else { return false }
        await read(id, agentId: agentId, agents: agents)
        reading.remove(id)
        return entries[id] != nil || workErrors[id] != nil
    }

    /// Reads a block's newest entries over the older ones held, or, with `earlier`, the page before the oldest held. Reading a
    /// block the agent works in (or just stopped working in) sets the live thought from its `in_flight`.
    func read(_ id: String, agentId: String, agents: AgentsStore, earlier loadEarlier: Bool = false) async {
        let before = loadEarlier ? earlier[id] : nil
        if loadEarlier && before == nil { return }
        let ticket = (workReads[id] ?? 0) + 1
        workReads[id] = ticket
        do {
            let page = try await agents.work(agentId: agentId, workId: id, limit: Self.workPage, before: before)
            guard ticket == workReads[id] else { return }
            let held = entries[id] ?? []
            if loadEarlier {
                entries[id] = page.entries + held
                earlier[id] = page.nextBefore
            } else {
                let first = page.entries.first?.ord ?? .max
                entries[id] = held.filter { $0.ord < first } + page.entries
                if held.isEmpty { earlier[id] = page.nextBefore }
                if blocks[id]?.running == true || wasRunning.contains(id) || page.inFlight != nil {
                    agents.seedThought(agentId: agentId, inFlight: page.inFlight)
                }
            }
            workErrors[id] = nil
        } catch is CancellationError {
            return
        } catch {
            if ticket == workReads[id] { workErrors[id] = error.localizedDescription }
        }
    }
}
