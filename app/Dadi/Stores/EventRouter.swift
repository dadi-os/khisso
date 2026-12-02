import Foundation

/// The one consumer of Hath's event stream: each event goes to the threads and to the agents, and each (re)connect reads
/// both again, since the stream does not replay what happened while it was down.
@MainActor
final class EventRouter {
    private let hath: HathClient
    private let threads: ThreadsStore
    private let agents: AgentsStore

    init(hath: HathClient, threads: ThreadsStore, agents: AgentsStore) {
        self.hath = hath
        self.threads = threads
        self.agents = agents
    }

    /// Follows Hath's events until cancelled.
    func follow() async {
        await ReconnectingStream(name: "Hath", open: hath.events).run(connected: {
            agents.dropThoughts()
            try await agents.loadRoster()
            await threads.reconnected()
        }, received: { event in
            await threads.apply(event)
            await agents.apply(event)
        })
    }
}
