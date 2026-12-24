import Foundation
import Testing
@testable import Khisso

/// Hath's agent presence: presence and its events decode as Hath sends them, and the agents store follows them without
/// deriving a state of its own.
@MainActor
struct PresenceTests {
    @Test func decodesAWaitingPresence() throws {
        let json = #"""
        {"state":"waiting","activity":"Waiting on a browser helper (piazza.com) and finance-specialist",
         "waiting_on":[{"kind":"helper","task":"task/browser/3f2a","helper":"browser","status":"working","host":"piazza.com"},{"kind":"agent","agent_id":"finance-specialist"}],
         "since":"2026-11-29T17:55:40.000Z"}
        """#
        let presence = try ServiceJSON.decoder.decode(Presence.self, from: Data(json.utf8))
        #expect(presence.state == .waiting && presence.waitingOn.count == 2)
        #expect(presence.waitingOn[0].host == "piazza.com" && presence.waitingOn[1].agentId == "finance-specialist")
        let idle = try ServiceJSON.decoder.decode(Presence.self, from: Data(#"{"state":"idle","activity":null,"waiting_on":[],"since":null}"#.utf8))
        #expect(idle == .quiet)
    }

    @Test func readsPresenceAndThoughtEvents() async throws {
        let lines = AsyncStream<String> { continuation in
            continuation.yield(#"data: {"type":"agent_presence","agent_id":"a","presence":{"state":"working","activity":"Thinking","waiting_on":[],"since":"2026-11-29T18:00:02.114Z"},"at":"2026-11-29T18:00:02.200Z"}"#)
            continuation.yield(#"data: {"type":"agent_thought","agent_id":"a","step":2,"text":"…the quiz is Thursday","thinking":"the quiz is Thursday","seq":1,"at":"2026-11-29T18:00:03.000Z"}"#)
            continuation.yield(#"data: {"type":"agent_spawned","agent_id":"b","at":"2026-11-29T18:00:03.000Z"}"#)
            continuation.finish()
        }
        var got: [HathEvent] = []
        for try await event in HathClient.events(from: lines) { got.append(event) }
        guard case .agentPresence("a", let presence) = got[0] else { Issue.record("not a presence: \(got[0])"); return }
        #expect(presence.state == .working && presence.activity == "Thinking")
        guard case .agentThought("a", let thought) = got[1] else { Issue.record("not a thought: \(got[1])"); return }
        #expect(thought.step == 2 && thought.thinking == "the quiz is Thursday")
        #expect(got[2] == .unhandled(type: "agent_spawned"))
    }

    /// A store over the harness's stubbed Hath, its roster read.
    private func store() async throws -> AgentsStore {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let agents = AgentsStore(hath: HathClient(session: URLSession(configuration: config)))
        try await agents.loadRoster()
        return agents
    }

    private static func presence(_ state: AgentState, _ activity: String?) -> Presence {
        Presence(state: state, activity: activity, waitingOn: [], since: .now)
    }

    @Test func presenceEventsMoveTheRoster() async throws {
        let agents = try await store()
        #expect(agents.presence(of: "efficiency-specialist").state == .waiting)
        await agents.apply(.agentPresence(agentId: "efficiency-specialist", presence: Self.presence(.working, "Thinking")))
        #expect(agents.presence(of: "efficiency-specialist").state == .working)
        await agents.apply(.agentPresence(agentId: "efficiency-specialist", presence: .quiet))
        #expect(agents.presence(of: "efficiency-specialist") == .quiet)
    }

    @Test func workEventsLeaveTheStateToPresence() async throws {
        let agents = try await store()
        await agents.apply(.workChanged(agentId: "efficiency-specialist"))
        #expect(agents.presence(of: "efficiency-specialist").state == .waiting, "a work event does not flip the state; presence does")
        #expect(agents.workChanges["efficiency-specialist"] == 1)
    }
}
