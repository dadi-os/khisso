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

    /// A tab is pinned or not; an agent's tab is never pinned. Nas's `favorite` fields are in the fixture and change nothing.
    @Test func groupsATabsByTheirRole() throws {
        let tree = try decode()
        #expect(tree.pinned(in: "w-bc0b1467").map(\.id) == ["t-0959bd61"])
        #expect(tree.unpinned(in: "w-12625c1c").map(\.id) == ["t-19eb4da6"])
    }
}

@Suite struct WebFavoriteRemovalTests {
    /// A tree with no `favorite` anywhere decodes as one that has them: the field is neither required nor read.
    @Test func decodesWithAndWithoutNasFavorites() throws {
        let tab = #"{"id":"t-1","workspace_id":"w-1","order":0,"pinned":true,EXTRA"where":"local","state":"frozen","loading":false,"can_back":false,"can_forward":false,"created_by":"user"}"#
        func tree(_ extra: String, _ top: String) -> Data {
            Data((#"{"rev":1,"workspaces":[{"id":"w-1","name":"P","order":0}],"#+top+#""tabs":["#+tab.replacingOccurrences(of: "EXTRA", with: extra)+"]}").utf8)
        }
        let with = try ServiceJSON.decoder.decode(WebTree.self, from: tree(#""favorite":true,"#, #""favorites":["t-1"],"#))
        let without = try ServiceJSON.decoder.decode(WebTree.self, from: tree("", ""))
        #expect(with == without)
        #expect(with.pinned(in: "w-1").map(\.id) == ["t-1"])
    }

    /// Pinning is the only thing a tab write sends.
    @Test func aTabWriteCarriesOnlyThePin() throws {
        let json = try #require(try JSONSerialization.jsonObject(with: ServiceJSON.verbatimEncoder.encode(WebTabPatch(pinned: true))) as? [String: Any])
        #expect(json.keys.sorted() == ["pinned"])
    }
}

@Suite struct WebStripTests {
    private static func tab(_ id: String, _ workspace: String, order: Int, pinned: Bool = false) -> String {
        #"{"id":"\#(id)","workspace_id":"\#(workspace)","order":\#(order),"pinned":\#(pinned),"where":"local","state":"frozen","loading":false,"can_back":false,"can_forward":false,"created_by":"user"}"#
    }

    /// Two workspaces: `w-1` with pinned `p1`, `p2` (orders 5, 2) and unpinned `u1`, `u2`; `w-9` an agent's with live tab `a1`.
    private static func tree() throws -> WebTree {
        let tabs = [tab("u2", "w-1", order: 9), tab("p1", "w-1", order: 5, pinned: true), tab("u1", "w-1", order: 1), tab("p2", "w-1", order: 2, pinned: true), tab("a1", "w-9", order: 0)]
        let json = #"{"rev":1,"workspaces":[{"id":"w-1","name":"Personal","order":0},{"id":"w-9","name":"agent","order":9,"owner":{"kind":"agent","agent_id":"x"},"live":true}],"tabs":["# + tabs.joined(separator: ",") + "]}"
        return try ServiceJSON.decoder.decode(WebTree.self, from: Data(json.utf8))
    }

    /// The strip is the pinned tabs in order, then the unpinned ones; the agents' strip is their live tabs.
    @Test func ordersPinnedBeforeUnpinned() throws {
        let tree = try Self.tree()
        #expect(tree.strip(of: .workspace("w-1")).map(\.id) == ["p2", "p1", "u1", "u2"])
        #expect(tree.strip(of: .agents).map(\.id) == ["a1"])
        #expect(tree.strip(of: .workspace("w-none")).isEmpty)
    }

    /// A swipe moves one place along the strip and stops at the ends.
    @Test func neighboursStopAtTheEnds() throws {
        let tree = try Self.tree()
        let area = WebArea.workspace("w-1")
        #expect(tree.neighbour(of: "p1", step: 1, in: area)?.id == "u1")
        #expect(tree.neighbour(of: "u1", step: -1, in: area)?.id == "p1")
        #expect(tree.neighbour(of: "p2", step: -1, in: area) == nil)
        #expect(tree.neighbour(of: "u2", step: 1, in: area) == nil)
        #expect(tree.neighbour(of: "missing", step: 1, in: area) == nil)
    }

    /// Closing shows the next tab, else the one before, else nothing (the list).
    @Test func closingChoosesASuccessor() throws {
        let tree = try Self.tree()
        let area = WebArea.workspace("w-1")
        #expect(tree.successor(closing: "p1", in: area)?.id == "u1")
        #expect(tree.successor(closing: "u2", in: area)?.id == "u1")
        #expect(tree.successor(closing: "a1", in: .agents) == nil)
    }
}

@Suite struct WebBarSwipeTests {
    /// Across moves along the strip (left is the next tab), down returns to the list, and short or upward drags do nothing.
    @Test func readsTheAxisAndDistance() {
        #expect(WebBarSwipe.read(CGSize(width: -80, height: 10)) == .next)
        #expect(WebBarSwipe.read(CGSize(width: 80, height: -10)) == .previous)
        #expect(WebBarSwipe.read(CGSize(width: 5, height: 90)) == .list)
        #expect(WebBarSwipe.read(CGSize(width: 5, height: -90)) == nil)
        #expect(WebBarSwipe.read(CGSize(width: -20, height: 10)) == nil)
        #expect(WebBarSwipe.read(CGSize(width: 60, height: 70)) == .list)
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

@Suite struct WebSignInTests {
    private static let secret = "correct horse"
    /// Sealed by Python's AES-GCM with the key and associated data below: nonce 00..0b, then ciphertext and tag.
    private static let blob = "000102030405060708090a0b32a496e125cb990847699277a47b4496fd55bcd3c9bd536c815f786c093af05d454c664b5e1af1fd83ebe5c2378448fd01efacebc23f27a3cb833f246f103ac9a67baa91b1bbf7d56cb0f6c1cfe772d41c7ed3b0627ce927f24fa2c9c5936889c54a243689b7fa7369364d51a73a7ddc3b975355fd48743b83458b02c2aaed94cba85dbc3e68c46a1481e1f4a46646b46a474a32847f8884f9b326a4e2c33daacfbfc01417cc7fa54d0abe1612624d4bc41ca8f0d13ebcf3026be1bc6ee0d7c6f5df1df5ea5961b637beb8f0b630388e02e4ac39107a66e35843844a9e64"

    private static func bytes(_ hex: String) -> Data {
        Data(stride(from: 0, to: hex.count, by: 2).map { UInt8(hex[hex.index(hex.startIndex, offsetBy: $0)..<hex.index(hex.startIndex, offsetBy: $0 + 2)], radix: 16)! })
    }

    /// A blob sealed outside this code, in Thaali's format, opens with the key derived from the same secret.
    @Test func opensABlobSealedInThaalisFormat() throws {
        let sign = try WebSignIn.open(Self.bytes(Self.blob), with: WebSignIn.key(secret: Self.secret), workspace: "w-bc0b1467")
        #expect(sign.cookies.first?.name == "sess" && sign.cookies.first?.httpOnly == true && sign.cookies.first?.sameSite == "Lax")
        #expect(sign.localStorage["https://example.com"]?["kk"] == "vv")
    }

    /// It opens only for its own workspace and its own key.
    @Test func refusesAnotherWorkspaceOrKey() {
        #expect(throws: WebSignInError.wrongKey) { try WebSignIn.open(Self.bytes(Self.blob), with: WebSignIn.key(secret: Self.secret), workspace: "w-other") }
        #expect(throws: WebSignInError.wrongKey) { try WebSignIn.open(Self.bytes(Self.blob), with: WebSignIn.key(secret: "wrong"), workspace: "w-bc0b1467") }
    }

    /// What is sealed here opens here, and a fresh nonce makes two seals differ.
    @Test func roundTrips() throws {
        let key = WebSignIn.key(secret: Self.secret)
        let sign = WebSignIn(localStorage: ["https://a.test": ["k": "v"]])
        let one = try sign.sealed(with: key, workspace: "w-1")
        #expect(try WebSignIn.open(one, with: key, workspace: "w-1") == sign)
        #expect(try sign.sealed(with: key, workspace: "w-1") != one)
    }

    /// This device's cookies replace the blob's for each domain it holds; other domains stay.
    @Test func mergesPerDomain() {
        func cookie(_ domain: String, _ value: String) -> WebSavedCookie {
            WebSavedCookie(HTTPCookie(properties: [.name: "c", .value: value, .domain: domain, .path: "/"])!)
        }
        let blob = WebSignIn(cookies: [cookie("a.test", "old"), cookie("b.test", "keep")])
        let merged = blob.merged(with: WebSignIn(cookies: [cookie("a.test", "new")]))
        #expect(Set(merged.cookies.map(\.value)) == ["new", "keep"])
    }
}
