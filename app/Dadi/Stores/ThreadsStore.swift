import Foundation

/// A router run that failed, with its own message.
struct RouterFailure: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

/// The agent threads and the router for Home and every thread, from GET /threads and Hath's events: each thread's summary and
/// unread count, the messages a thread opens on, the router runs in flight, and Ankur's words sent to an agent or the router.
@MainActor
@Observable
final class ThreadsStore {
    private let hath: HathClient

    private(set) var threads: [ThreadSummary] = []
    /// Each agent's messages as last read, so a thread opens already laid out instead of filling in during its push.
    private(set) var history: [String: [DurableMessage]] = [:]
    /// The router runs in flight, by id: runs overlap, so the router is active while any is.
    private(set) var routerRuns: Set<String> = []
    /// The newest router failure, so a device that did not send the words can say so.
    private(set) var routerFailure: RouterFailure?
    /// The newest message from the event stream, for the open thread to pick up.
    private(set) var live: HathEvent?
    /// Bumped each time the event stream connects. The stream does not replay what happened while it was down, so the open
    /// thread reloads on it.
    private(set) var connections = 0
    /// Why the threads could not be read.
    private(set) var error: String?
    /// Why the router's runs or a read mark could not be handled; shown as a toast, not as the agents' error.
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

    /// True while the router is choosing whom Ankur's words go to.
    var routing: Bool { !routerRuns.isEmpty }

    /// Ankur's unread replies across every thread.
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
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Loads the router runs already in flight, for a connection that opens mid-run.
    func loadRouter() async {
        do {
            routerRuns = Set(try await hath.routerRuns().map(\.runId))
        } catch {
            sideProblem = "Couldn't read the router: \(error.localizedDescription)"
        }
    }

    /// Reads `agentId`'s messages ahead of its thread opening. A failure is left to the thread, which reads again and shows why.
    func preloadThread(agentId: String) async {
        if let messages = try? await hath.messages(agentId: agentId) {
            history[agentId] = messages.shown
        }
    }

    /// How many of the newest threads keep their messages read ahead, so tapping one pushes at once.
    static let warmThreads = 8

    /// Reads ahead the messages of the newest `warmThreads` threads that have none held yet, one at a time, so opening any of
    /// them pushes a thread that is already laid out. Live messages keep them current (`apply`); the thread reads again as
    /// it opens. A failed read is left for the tap, which reads before it pushes.
    func warmHistories() async {
        for thread in threads.prefix(Self.warmThreads) where history[thread.agentId] == nil {
            guard !Task.isCancelled else { return }
            await preloadThread(agentId: thread.agentId)
        }
    }

    /// `agentId`'s messages, oldest first.
    func messages(agentId: String) async throws -> [DurableMessage] {
        try await hath.messages(agentId: agentId)
    }

    /// Tells Hath that Ankur has read `agentId`'s thread through `seq`, so every device clears it, and clears it here at
    /// once. A refusal is a side problem, shown as a toast: it must not replace the agents list with an error.
    func markRead(agentId: String, through seq: Int) async {
        guard let thread = threads.first(where: { $0.agentId == agentId }), thread.readSeq.map({ $0 < seq }) ?? true else { return }
        do {
            let mark = try await hath.markRead(agentId, through: seq)
            setRead(agentId, readSeq: mark.readSeq, unread: mark.unread)
        } catch is CancellationError {
            return
        } catch {
            sideProblem = "Couldn't mark \(agentId) read: \(error.localizedDescription)"
        }
    }

    /// Marks `agentId`'s thread read through its newest message, as opening it would, from the list's hold menu. The messages
    /// are read first, since the list knows only the unread count; a failure is a side problem, like any read mark's.
    func markAllRead(agentId: String) async {
        do {
            let messages = try await hath.messages(agentId: agentId).shown
            history[agentId] = messages
            guard let newest = messages.last?.seq else { return }
            await markRead(agentId: agentId, through: newest)
        } catch is CancellationError {
            return
        } catch {
            sideProblem = "Couldn't mark \(name(of: agentId)) read: \(error.localizedDescription)"
        }
    }

    /// Sends `content` to `agentId`.
    func send(_ content: String, to agentId: String) async throws -> PostMessageResponse {
        try await hath.send(content, to: agentId)
    }

    /// Hands `content` to the router, which chooses whom it goes to.
    func route(_ content: String) async throws -> PostRouterResponse {
        try await hath.route(content)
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
            live = event
            if message.inHumanThread, message.kind != .notice, message.kind != .utterance, var held = history[agentId], !held.contains(where: { $0.seq == message.seq }) {
                held.append(message)
                history[agentId] = held.sorted { $0.seq < $1.seq }
            }
            await load()
        case .threadRead(let agentId, let readSeq, let unread):
            setRead(agentId, readSeq: readSeq, unread: unread)
        case .routerStarted(let runId):
            routerRuns.insert(runId)
        case .routerFinished(let runId):
            routerRuns.remove(runId)
        case .routerFailed(let runId, let message):
            routerRuns.remove(runId)
            routerFailure = RouterFailure(message: message)
        case .wakeStarted, .wakeActivity, .wakeEnded, .schedulesChanged, .agentPresence, .agentThought, .unhandled:
            break
        }
    }

    private func setRead(_ agentId: String, readSeq: Int, unread: Int) {
        guard let index = threads.firstIndex(where: { $0.agentId == agentId }) else { return }
        threads[index].readSeq = readSeq
        threads[index].unread = unread
    }
}
