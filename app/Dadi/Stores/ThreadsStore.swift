import Foundation

/// An utterance the router failed to route, with its own message.
struct RouterFailure: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

/// The agent threads and the router for Home and every thread, from GET /threads, GET /agents/:id/thread and Hath's events:
/// each thread's summary and unread count, the history each thread holds (its pages merged by key, ThreadHistory), whether the
/// router is routing, and the owner's words sent to an agent or the router.
@MainActor
@Observable
final class ThreadsStore {
    private let hath: HathClient

    private(set) var threads: [ThreadSummary] = []
    /// Each agent's thread as held: the newest page and the older pages read since, so a thread opens already laid out
    /// instead of filling in during its push.
    private(set) var history: [String: ThreadHistory] = [:]
    /// Per agent, the page before its oldest held is being read.
    private(set) var readingOlder: Set<String> = []
    /// Per agent, why the page before its oldest held could not be read.
    private(set) var olderErrors: [String: String] = [:]
    /// True while the router is choosing whom the owner's words go to: from `router_started` (or GET /router) until the next
    /// router event.
    private(set) var routing = false
    /// The newest router failure, so a device that did not send the words can say so.
    private(set) var routerFailure: RouterFailure?
    /// Per agent, bumped on each thread message in its thread from the event stream, so an open thread reads its newest page.
    private(set) var messageChanges: [String: Int] = [:]
    /// Bumped each time the event stream connects. The stream does not replay what happened while it was down, so the open
    /// thread reloads on it.
    private(set) var connections = 0
    /// Why the threads could not be read.
    private(set) var error: String?
    /// Why the router or a read mark could not be handled; shown on the Agents page as a line over the list, not as the
    /// agents' error, until the router or a read mark next answers.
    private(set) var sideProblem: String?
    /// True once the threads have been read at least once.
    private(set) var loaded = false

    /// A store over `hath`; `seeded` starts it from the threads Hath last listed on this phone, so the first paint is real.
    init(hath: HathClient, seeded: Bool = false) {
        self.hath = hath
        if seeded, let kept = HathClient.cachedThreads() {
            threads = kept
            loaded = true
        }
    }

    /// What the agent list shows before it has rows.
    var phase: LoadPhase { LoadPhase(loaded: loaded, error: error, isEmpty: threads.isEmpty) }

    /// Units of history one page of a thread holds (Hath's default: each message and each work entry counts one).
    static let page = 100

    /// The owner's unread replies across every thread.
    var unread: Int { threads.reduce(0) { $0 + $1.unread } }

    /// The display name of an agent's thread; the id until the thread is known.
    func name(of agentId: String) -> String {
        threads.first { $0.agentId == agentId }?.agentName ?? agentId
    }

    /// Loads every thread.
    func load() async {
        do {
            threads = try await hath.threads()
            loaded = true
            error = nil
            Health.shared.clear("threads")
        } catch {
            self.error = error.localizedDescription
            if loaded { Health.shared.set(.init(key: "threads", symbol: "bubble.left.and.exclamationmark.bubble.right", label: "Chats not refreshing", detail: error.localizedDescription)) }
        }
    }

    /// Reads whether the router is routing, for a connection that opens while it routes.
    func loadRouter() async {
        do {
            routing = try await hath.routing()
            sideProblem = nil
        } catch {
            sideProblem = "Couldn't read the router: \(error.localizedDescription)"
        }
    }

    /// Counts the reads of each agent's newest page; a read whose number is no longer the newest drops its answer, since
    /// reads overlap (an event starts one before the last returns).
    private var newestReads: [String: Int] = [:]

    /// Reads the newest page of `agentId`'s thread and merges it into what is held (ThreadHistory.newest). Returns the page,
    /// whose running block's `in_flight` sets the live thought, or nil when a newer read started meanwhile.
    @discardableResult
    func readNewest(agentId: String) async throws -> ThreadPage? {
        let ticket = (newestReads[agentId] ?? 0) + 1
        newestReads[agentId] = ticket
        let page = try await hath.thread(agentId: agentId, limit: Self.page)
        guard newestReads[agentId] == ticket else { return nil }
        history[agentId] = ThreadHistory.newest(page, over: history[agentId])
        return page
    }

    /// Reads the page before the oldest held of `agentId`'s thread and merges it in. One read at a time; a page read while
    /// the held history was replaced (a newest page that lost track of it) is dropped.
    func readOlder(agentId: String) async {
        guard let cursor = history[agentId]?.nextBefore, readingOlder.insert(agentId).inserted else { return }
        defer { readingOlder.remove(agentId) }
        do {
            let page = try await hath.thread(agentId: agentId, limit: Self.page, before: cursor)
            guard let held = history[agentId], held.nextBefore == cursor else { return }
            history[agentId] = held.older(page)
            olderErrors[agentId] = nil
        } catch is CancellationError {
            return
        } catch {
            olderErrors[agentId] = error.localizedDescription
        }
    }

    /// Reads `agentId`'s newest page ahead of its thread opening. A failure is left to the thread, which reads again and shows
    /// why.
    func preloadThread(agentId: String) async {
        _ = try? await readNewest(agentId: agentId)
    }

    /// Waits for `preloadThread` at most `seconds`, then returns while the read carries on; a thread opens once its messages
    /// are held or this long has passed, so a slow or unreachable box never leaves a tap looking dead (the thread shows its
    /// own loading and error states).
    func preloadThread(agentId: String, upTo seconds: Double) async {
        let read = Task { await preloadThread(agentId: agentId) }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await read.value }
            group.addTask { try? await Task.sleep(for: .seconds(seconds)) }
            await group.next()
            group.cancelAll()
        }
    }

    /// How many of the newest threads keep their messages read ahead, so tapping one pushes at once.
    static let warmThreads = 8

    /// Reads ahead the newest page of the newest `warmThreads` threads that have none held yet, one at a time, so opening any
    /// of them pushes a thread that is already laid out; the thread reads again as it opens. A failed read is left for the
    /// tap, which reads before it pushes.
    func warmHistories() async {
        for thread in threads.prefix(Self.warmThreads) where history[thread.agentId] == nil {
            guard !Task.isCancelled else { return }
            await preloadThread(agentId: thread.agentId)
        }
    }

    /// Tells Hath that the owner has read `agentId`'s thread through `seq`, so every device clears it, and clears it here at
    /// once. A refusal is a side problem, a line over the list: it must not replace the agents list with an error.
    func markRead(agentId: String, through seq: Int) async {
        guard let thread = threads.first(where: { $0.agentId == agentId }), thread.readSeq.map({ $0 < seq }) ?? true else { return }
        do {
            let mark = try await LocalNotice.watching("read.\(agentId)", "Couldn’t mark \(name(of: agentId)) read") { try await hath.markRead(agentId, through: seq) }
            setRead(agentId, readSeq: mark.readSeq, unread: mark.unread)
            sideProblem = nil
            await NotificationClear.remove(agentId: agentId, through: seq)
        } catch is CancellationError {
            return
        } catch {
            sideProblem = "Couldn't mark \(agentId) read: \(error.localizedDescription)"
        }
    }

    /// Marks `agentId`'s thread read through its newest message, as opening it would, from the list's hold menu. The newest
    /// message is read first, since the list knows only the unread count; a failure is a side problem, like any read mark's.
    func markAllRead(agentId: String) async {
        do {
            guard let newest = try await hath.messages(agentId: agentId, limit: 20).shown.last?.seq else { return }
            await markRead(agentId: agentId, through: newest)
        } catch is CancellationError {
            return
        } catch {
            sideProblem = "Couldn't mark \(name(of: agentId)) read: \(error.localizedDescription)"
        }
    }

    /// The agent whose thread is open and in front, where a send that fails is said on the message itself.
    var front: String?

    /// Sends `content` to `agentId`. A failure is also posted as a notice unless that thread is in front, which says it.
    func send(_ content: String, to agentId: String) async throws -> PostMessageResponse {
        try await LocalNotice.watching("send.\(agentId)", "Not sent to \(name(of: agentId))", unless: { _ in self.front == agentId }) { try await hath.send(content, to: agentId) }
    }

    /// Hands `content` to the router, which chooses whom it goes to.
    func route(_ content: String) async throws -> PostRouterResponse {
        try await LocalNotice.watching("send.dadi", "Not sent", unless: Self.hathTells) { try await hath.route(content) }
    }

    /// Whether Hath took the words and then failed to route them, which it notifies itself (`route_failed`). A box that was
    /// never reached, and a refusal before routing began, are this phone's to tell.
    nonisolated static func hathTells(_ error: Error) -> Bool {
        guard let error = error as? ServiceError else { return false }
        return !["router_busy", "invalid_request", "unexpected_response"].contains(error.type)
    }

    /// Reads what the stream may have missed while it was down.
    func reconnected() async {
        await load()
        await loadRouter()
        connections += 1
    }

    /// Applies one of Hath's events to the threads and the router.
    func apply(_ event: HathEvent) async {
        switch event {
        case .message(let agentId, let message):
            if message.inHumanThread { messageChanges[agentId, default: 0] += 1 }
            await load()
        case .threadRead(let agentId, let readSeq, let unread):
            setRead(agentId, readSeq: readSeq, unread: unread)
        case .routerStarted:
            routing = true
            routerFailure = nil
        case .routerFinished:
            routing = false
        case .routerFailed(let message):
            routing = false
            routerFailure = RouterFailure(message: message)
        case .workChanged, .schedulesChanged, .agentPresence, .agentThought, .unhandled:
            break
        }
    }

    private func setRead(_ agentId: String, readSeq: Int, unread: Int) {
        guard let index = threads.firstIndex(where: { $0.agentId == agentId }) else { return }
        threads[index].readSeq = readSeq
        threads[index].unread = unread
    }
}
