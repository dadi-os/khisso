import Foundation

/// ThreadRuns is what a thread holds of its agent's runs: every run back to its oldest message, the runs Ankur opened, and each open run's entries
/// (also kept in the shared RunCache, so a thread opened again draws them at once). It reads the page again when a run of
/// the agent starts or ends and at most once a second while one runs, with the entries of every open run still running. Reads
/// overlap (a new event starts one before the last returns), so only the newest read of the list, and of each run, is kept:
/// an older answer landing late would otherwise put a run that has ended back to running.
@MainActor @Observable
final class ThreadRuns {
    /// Runs one page lists.
    static let pageSize = 50

    /// The agent's runs from the newest back past the oldest message the thread holds, newest first.
    private(set) var runs: [RunSummary] = []
    /// Where the page after the oldest held run starts; nil when there is none or nothing is held.
    private var older: RunCursor?
    /// Each run's entries as last read, by run id.
    private(set) var details: [String: RunDetail] = RunCache.shared.details
    /// Why a run's entries could not be read, by run id.
    private(set) var detailErrors: [String: String] = [:]
    /// Why the runs could not be read, when the last read failed.
    private(set) var problem: String?
    /// The runs Ankur opened, by id.
    private(set) var open: Set<String> = []
    /// Where each open run's block (its button and entries) sits in the thread's scroll view, by run id, as last laid out;
    /// read only when a run opens, so writing it on every scroll frame redraws nothing.
    @ObservationIgnored var frames: [String: CGRect] = [:]
    /// Counts the reads of the list; a read whose number is no longer the newest drops its answer.
    private var listReads = 0
    /// Counts the reads of each run's entries, by run id, to the same end.
    private var runReads: [String: Int] = [:]

    /// Reads the newest page of the agent's runs over the ones held, then older pages until the runs reach back past `since`
    /// (the oldest message the thread holds), then the entries of each open run that still runs.
    func load(agentId: String, since: Date?, agents: AgentsStore) async {
        guard let since else { return }
        listReads += 1
        let ticket = listReads
        do {
            let first = try await agents.runs(agentId: agentId, limit: Self.pageSize)
            guard ticket == listReads else { return }
            if runs.isEmpty { older = first.nextBefore }
            let oldestFresh = first.runs.last?.startedAt ?? .distantPast
            var merged = first.runs + runs.filter { $0.startedAt < oldestFresh }
            while let cursor = older, (merged.last?.startedAt ?? .distantPast) >= since {
                let page = try await agents.runs(agentId: agentId, limit: Self.pageSize, before: cursor)
                guard ticket == listReads else { return }
                merged += page.runs
                older = page.nextBefore
            }
            runs = merged
            problem = nil
        } catch is CancellationError {
            return
        } catch {
            if ticket == listReads { problem = error.localizedDescription }
        }
        guard ticket == listReads else { return }
        for run in runs where run.endedAt == nil && open.contains(run.id) {
            await read(run.id, agentId: agentId, agents: agents)
        }
    }

    /// Opens a run or closes it; true when it opened.
    func flip(_ run: RunSummary) -> Bool {
        guard open.remove(run.id) == nil else { return false }
        open.insert(run.id)
        return true
    }

    /// Reads an opened run's entries when none are held or it still runs.
    func readOpened(_ run: RunSummary, agents: AgentsStore) async {
        if details[run.id] == nil || run.endedAt == nil { await read(run.id, agentId: run.agentId, agents: agents) }
    }

    /// Reads one run's entries, seeding the live thought from its step in flight.
    func read(_ runId: String, agentId: String, agents: AgentsStore) async {
        let ticket = (runReads[runId] ?? 0) + 1
        runReads[runId] = ticket
        do {
            let detail = try await agents.run(agentId: agentId, runId: runId)
            guard ticket == runReads[runId] else { return }
            details[runId] = detail
            detailErrors[runId] = nil
            RunCache.shared.keep(detail, for: runId)
            if let inFlight = detail.inFlight { agents.seedThought(agentId: agentId, runId: runId, inFlight: inFlight) }
        } catch is CancellationError {
            return
        } catch {
            if ticket == runReads[runId] { detailErrors[runId] = error.localizedDescription }
        }
    }

    /// Places every run of the agent among `messages` (oldest first), whatever started it: each after the last message written
    /// before it started, oldest first, by that message's seq. Runs that began before the oldest message are outside what the
    /// thread has loaded and are left out.
    nonisolated static func placed(_ runs: [RunSummary], in messages: [DurableMessage]) -> [Int: [RunSummary]] {
        var placed: [Int: [RunSummary]] = [:]
        for run in runs.sorted(by: { $0.startedAt < $1.startedAt }) {
            guard let before = messages.last(where: { $0.createdAt <= run.startedAt }) else { continue }
            placed[before.seq, default: []].append(run)
        }
        return placed
    }
}
