import Foundation
import Testing
import UIKit
@testable import Khisso

/// Hath's agent icons and presence: the icon table covers the catalogue, presence and its events decode as Hath sends
/// them, and the agents store follows them without deriving a state of its own.
@MainActor
struct PresenceTests {
    /// The checked-in copy of `GET /icons` (catalogue version 1), in catalogue order. A new key lands here and in
    /// `AgentIconCatalogue.map` before Hath serves it.
    static let catalogue = [
        "briefcase", "building", "handshake", "chart", "target", "trophy", "megaphone", "graduation-cap", "book", "notebook", "flask",
        "calculator", "globe", "music", "palette", "leaf", "dollar", "wallet", "credit-card", "bank", "heart", "heart-pulse", "pill", "dumbbell",
        "stethoscope", "brain", "bed", "fork-knife", "house", "lightbulb", "key", "lock", "shield", "wrench", "gear", "cart", "gift", "calendar",
        "clock", "envelope", "chat", "phone", "camera", "film", "gamepad", "plane", "car", "map", "suitcase", "compass", "code", "terminal",
        "server", "database", "rocket", "bug", "puzzle", "cloud", "sparkles", "person", "people", "star", "flag", "folder", "document",
        "magnifier", "checklist", "inbox", "paw", "sun", "flame", "bolt", "scale",
    ]

    @Test func everyCatalogueKeyHasASymbolThatExists() {
        #expect(Self.catalogue.count == 73 && Set(Self.catalogue).count == 73)
        let unmapped = Self.catalogue.filter { AgentIconCatalogue.map[$0] == nil }
        #expect(unmapped.isEmpty, "map these icon keys to an SF Symbol in AgentIconCatalogue: \(unmapped)")
        let stray = Set(AgentIconCatalogue.map.keys).subtracting(Self.catalogue)
        #expect(stray.isEmpty, "keys mapped but not in the catalogue: \(stray.sorted())")
        let missing = AgentIconCatalogue.map.filter { UIImage(systemName: $0.value) == nil }.map(\.key)
        #expect(missing.isEmpty, "these keys name an SF Symbol iOS does not have: \(missing.sorted())")
        #expect(UIImage(systemName: AgentIconCatalogue.unknown) != nil && AgentIconCatalogue.symbol("no-such-key") == AgentIconCatalogue.unknown)
    }

    @Test func decodesAWaitingPresenceWithItsStanding() throws {
        let json = #"""
        {"state":"waiting","activity":"Waiting on a browser helper (piazza.com) and finance-specialist",
         "waiting_on":[{"kind":"helper","task":"task/browser/3f2a","helper":"browser","status":"working","host":"piazza.com"},{"kind":"agent","agent_id":"finance-specialist"}],
         "standing":{"status":"needs_input","seq":30112,"content":"Which section…","at":"2026-11-29T17:52:10.000Z"},
         "since":"2026-11-29T17:55:40.000Z"}
        """#
        let presence = try ServiceJSON.decoder.decode(Presence.self, from: Data(json.utf8))
        #expect(presence.state == .waiting && presence.waitingOn.count == 2)
        #expect(presence.waitingOn[0].host == "piazza.com" && presence.waitingOn[1].agentId == "finance-specialist")
        #expect(presence.standing == Standing(kind: .needsInput, seq: 30112, content: "Which section…", at: try #require(Date.hathInstant("2026-11-29T17:52:10.000Z"))))
        let idle = try ServiceJSON.decoder.decode(Presence.self, from: Data(#"{"state":"idle","activity":null,"waiting_on":[],"standing":null,"since":null}"#.utf8))
        #expect(idle == .quiet)
    }

    @Test func readsPresenceAndThoughtEventsFromTheStream() async throws {
        let lines = AsyncStream<String> { continuation in
            continuation.yield(#"data: {"type":"agent_presence","agent_id":"a","presence":{"state":"working","activity":"Thinking","waiting_on":[],"standing":null,"since":"2026-11-29T18:00:02.114Z"},"at":"2026-11-29T18:00:02.200Z"}"#)
            continuation.yield(#"data: {"type":"agent_thought","agent_id":"a","wake_id":"w1","step":2,"text":"…the quiz is Thursday","at":"2026-11-29T18:00:03.000Z"}"#)
            continuation.yield(#"data: {"type":"agent_spawned","agent_id":"b","at":"2026-11-29T18:00:03.000Z"}"#)
            continuation.finish()
        }
        var got: [HathEvent] = []
        for try await event in HathClient.events(from: lines) { got.append(event) }
        guard case .agentPresence("a", let presence) = got[0] else { Issue.record("not a presence: \(got[0])"); return }
        #expect(presence.state == .working && presence.activity == "Thinking")
        guard case .agentThought(let thought) = got[1] else { Issue.record("not a thought: \(got[1])"); return }
        #expect(thought.wakeId == "w1" && thought.step == 2 && thought.text == "…the quiz is Thursday")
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
        Presence(state: state, activity: activity, waitingOn: [], standing: nil, since: .now)
    }

    @Test func presenceEventsMoveTheRosterAndEndThoughts() async throws {
        let agents = try await store()
        #expect(agents.icon(of: "cse-431-specialist") == "graduation-cap")
        #expect(agents.presence(of: "efficiency-specialist").state == .waiting)
        await agents.apply(.agentPresence(agentId: "efficiency-specialist", presence: Self.presence(.working, "Thinking")))
        #expect(agents.presence(of: "efficiency-specialist").state == .working)
        await agents.apply(.agentThought(AgentThought(agentId: "efficiency-specialist", wakeId: "w", step: 1, text: "first", at: .now)))
        #expect(agents.thought(of: "efficiency-specialist") == "first")
        await agents.apply(.agentThought(AgentThought(agentId: "efficiency-specialist", wakeId: "w", step: 0, text: "late", at: .now)))
        #expect(agents.thought(of: "efficiency-specialist") == "first")
        await agents.apply(.agentPresence(agentId: "efficiency-specialist", presence: Self.presence(.working, "Reading cse.msu.edu")))
        #expect(agents.thought(of: "efficiency-specialist") == nil)
        await agents.apply(.agentThought(AgentThought(agentId: "efficiency-specialist", wakeId: "w", step: 2, text: "second", at: .now)))
        await agents.apply(.agentPresence(agentId: "efficiency-specialist", presence: .quiet))
        #expect(agents.thought(of: "efficiency-specialist") == nil && agents.presence(of: "efficiency-specialist") == .quiet)
    }

    @Test func wakeEventsLeaveTheStateToPresence() async throws {
        let agents = try await store()
        await agents.apply(.wakeStarted(agentId: "efficiency-specialist", wakeId: "w"))
        #expect(agents.presence(of: "efficiency-specialist").state == .waiting, "a wake event does not flip the state; presence does")
        #expect(agents.counts(of: "efficiency-specialist") == nil, "counts are kept only for agents Hath says are working")
        await agents.apply(.wakeStarted(agentId: "networking-specialist", wakeId: "w"))
        #expect(agents.counts(of: "networking-specialist") != nil)
    }
}
