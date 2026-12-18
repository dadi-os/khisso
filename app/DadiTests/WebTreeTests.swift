import Foundation
import Testing
@testable import Khisso

@Suite struct WebTreeTests {
    /// GET /web/tree trimmed from the live box (2026-12-18): one user workspace holding a favorite local pointer, and one
    /// live agent workspace holding a working-free box tab; the other 240 agent workspaces are not live.
    static let tree = #"""
    {"rev":600,"workspaces":[
      {"id":"w-bc0b1467","name":"Personal","order":0,"created_at":"2026-12-18T05:16:11.149308531Z"},
      {"id":"w-c3ad2507","name":"application-bot-aerovironment","owner":{"kind":"agent","agent_id":"application-bot-aerovironment"},"live":false,"order":0,"created_at":"2026-12-17T08:23:24.507616436Z"},
      {"id":"w-12625c1c","name":"career-manager","owner":{"kind":"agent","agent_id":"career-manager"},"live":true,"order":105,"created_at":"2026-12-17T08:23:26.013268769Z"}],
     "favorites":["t-0959bd61"],
     "tabs":[
      {"id":"t-0959bd61","workspace_id":"w-bc0b1467","order":0,"pinned":true,"favorite":true,"where":"local","state":"frozen","loading":false,"url":"https://workspace.google.com/intl/en-US/gmail/#inbox","domain":"workspace.google.com","title":"Gmail","favicon_url":"/web/tabs/t-0959bd61/favicon?v=5d1630612955e092","snapshot_version":0,"can_back":true,"can_forward":false,"created_by":"user","created_at":"2026-12-18T05:16:19.261177715Z","last_used_at":"2026-12-18T22:44:45.332942183Z","last_opened_at":"2026-12-18T22:44:45.332942183Z"},
      {"id":"t-19eb4da6","workspace_id":"w-12625c1c","order":0,"pinned":false,"favorite":false,"where":"box","state":"live","loading":false,"url":"https://mail.google.com/mail/u/0/","domain":"mail.google.com","title":"Search results","favicon_url":"/web/tabs/t-19eb4da6/favicon?v=fa8b5a6bd1c983b5","snapshot_version":0,"can_back":true,"can_forward":false,"created_by":"agent:career-manager","created_at":"2026-12-18T22:20:08.422498016Z","last_used_at":"2026-12-18T22:28:41.180932362Z","expires_at":"2026-12-18T23:28:41.180932362Z","driving":{"task":"task/browser/5f74b0ee","since":"2026-12-18T22:26:09.172Z","instruction":"Stay on the Gmail inbox list"}}]}
    """#

    private func decode() throws -> WebTree {
        try ServiceJSON.decoder.decode(WebTree.self, from: Data(Self.tree.utf8))
    }

    /// The real tree decodes, fractional seconds of nine digits included.
    @Test func decodesTheLiveTree() throws {
        let tree = try decode()
        #expect(tree.rev == 600 && tree.tabs.count == 2)
        #expect(tree.tabs[0].place == .local && tree.tabs[1].place == .box)
        #expect(tree.tabs[1].driving?.run == "5f74b0ee")
    }

    /// Ankur's spaces come apart from the agents'; only a live agent workspace is listed.
    @Test func separatesSpacesAndLiveAgentWorkspaces() throws {
        let tree = try decode()
        #expect(tree.spaces.map(\.name) == ["Personal"])
        #expect(tree.agentSpaces.map(\.name) == ["career-manager"])
    }

    /// Favorites follow Nas's display order and leave the pinned list; an agent's tab is open, never pinned.
    @Test func groupsATabsByTheirRole() throws {
        let tree = try decode()
        #expect(tree.favoriteTabs.map(\.id) == ["t-0959bd61"])
        #expect(tree.pinned(in: "w-bc0b1467").isEmpty)
        #expect(tree.open(in: "w-12625c1c").map(\.id) == ["t-19eb4da6"])
    }
}

@Suite struct WebProfileTests {
    /// A space keeps one data store: the same id gives the same identifier, another id another, and it is a version 5 UUID.
    @Test func identifiesASpaceByItsWorkspaceId() {
        let a = WebProfile.identifier(for: "w-bc0b1467")
        #expect(a == WebProfile.identifier(for: "w-bc0b1467"))
        #expect(a != WebProfile.identifier(for: "w-12625c1c"))
        #expect(a.uuidString.dropFirst(14).first == "5")
    }

    /// What the address field means: an address, a bare host as https, else a search.
    @Test func readsAddressesAndSearches() {
        #expect(WebProfile.destination(for: "https://piazza.com/class")?.absoluteString == "https://piazza.com/class")
        #expect(WebProfile.destination(for: "piazza.com/class")?.absoluteString == "https://piazza.com/class")
        #expect(WebProfile.destination(for: "best pizza near me")?.host() == "www.google.com")
        #expect(WebProfile.destination(for: "  ") == nil)
    }
}
