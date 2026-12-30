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
     "folders":[],"tabs":[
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
        #expect(tree.tabs[1].driving?.route == "browser/5f74b0ee")
    }

    /// The owner's spaces come apart from the agents'; only a live agent workspace is listed.
    @Test func separatesSpacesAndLiveAgentWorkspaces() throws {
        let tree = try decode()
        #expect(tree.spaces.map(\.name) == ["Personal"])
        #expect(tree.agentSpaces.map(\.name) == ["career-manager"])
    }

    /// A tab is pinned or not; an agent's tab is never pinned. Nas's `favorite` fields are in the fixture and change nothing.
    @Test func groupsATabsByTheirRole() throws {
        let tree = try decode()
        #expect(tree.pinnedEntries(in: "w-bc0b1467").flatMap(\.tabs).map(\.id) == ["t-0959bd61"])
        #expect(tree.temporary(in: "w-12625c1c").map(\.id) == ["t-19eb4da6"])
    }
}

@Suite struct WebFavoriteRemovalTests {
    /// A tree with no `favorite` anywhere decodes as one that has them: the field is neither required nor read.
    @Test func decodesWithAndWithoutNasFavorites() throws {
        let tab = #"{"id":"t-1","workspace_id":"w-1","order":0,"pinned":true,EXTRA"where":"local","state":"frozen","loading":false,"can_back":false,"can_forward":false,"created_by":"user"}"#
        func tree(_ extra: String, _ top: String) -> Data {
            Data((#"{"rev":1,"workspaces":[{"id":"w-1","name":"P","order":0}],"#+top+#""folders":[],"tabs":["#+tab.replacingOccurrences(of: "EXTRA", with: extra)+"]}").utf8)
        }
        let with = try ServiceJSON.decoder.decode(WebTree.self, from: tree(#""favorite":true,"#, #""favorites":["t-1"],"#))
        let without = try ServiceJSON.decoder.decode(WebTree.self, from: tree("", ""))
        #expect(with == without)
        #expect(with.pinnedEntries(in: "w-1").flatMap(\.tabs).map(\.id) == ["t-1"])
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
        let json = #"{"rev":1,"workspaces":[{"id":"w-1","name":"Personal","order":0},{"id":"w-9","name":"agent","order":9,"owner":{"kind":"agent","agent_id":"x"},"live":true}],"folders":[],"tabs":["# + tabs.joined(separator: ",") + "]}"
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
    /// Across moves along the strip (left is the next tab), down dismisses the popover, and short or upward drags do nothing.
    @Test func readsTheAxisAndDistance() {
        #expect(WebBarSwipe.read(CGSize(width: -80, height: 10)) == .next)
        #expect(WebBarSwipe.read(CGSize(width: 80, height: -10)) == .previous)
        #expect(WebBarSwipe.read(CGSize(width: 5, height: 90)) == .dismiss)
        #expect(WebBarSwipe.read(CGSize(width: 5, height: -90)) == nil)
        #expect(WebBarSwipe.read(CGSize(width: -20, height: 10)) == nil)
        #expect(WebBarSwipe.read(CGSize(width: 60, height: 70)) == .dismiss)
    }
}

@Suite struct WebStartAddressTests {
    private static func tab(_ extra: String, pinned: Bool) throws -> WebTab {
        let json = #"{"id":"t-1","workspace_id":"w-1","order":0,"pinned":\#(pinned),\#(extra)"url":"https://now.test/page","where":"local","state":"frozen","loading":false,"can_back":false,"can_forward":false,"created_by":"user"}"#
        return try ServiceJSON.decoder.decode(WebTab.self, from: Data(json.utf8))
    }

    /// A pinned tab opens at its pinned address when Nas holds one; absent, or unpinned, it opens at where it is.
    @Test func pinnedTabsOpenAtTheirPinnedAddress() throws {
        #expect(try Self.tab(#""pinned_url":"https://pin.test/","#, pinned: true).startAddress == "https://pin.test/")
        #expect(try Self.tab("", pinned: true).startAddress == "https://now.test/page")
        #expect(try Self.tab(#""pinned_url":"https://pin.test/","#, pinned: false).startAddress == "https://now.test/page")
    }
}

@Suite struct WebTabEndTests {
    /// A loaded page is closed, an unloaded pointer is deleted, and the words and the order of danger follow.
    @Test func aLoadedTabClosesAndAnUnloadedOneDeletes() {
        #expect(WebTabEnd(loaded: true) == .close && WebTabEnd(loaded: false) == .delete)
        #expect(WebTabEnd.close.title == "Close" && WebTabEnd.delete.title == "Delete")
        #expect(WebTabEnd.close.symbol != WebTabEnd.delete.symbol)
    }

    /// A link's new tab asks Nas to place it right after the current tab, or first when the current tab is pinned (`""`); a plain
    /// new tab sends neither field.
    @Test func aNewTabBodyCarriesItsPlace() throws {
        func keys(_ create: WebTabCreate) throws -> [String: Any] {
            try #require(try JSONSerialization.jsonObject(with: ServiceJSON.verbatimEncoder.encode(create)) as? [String: Any])
        }
        let after = try keys(WebTabCreate(where_: "local", url: "https://a.test", after: "t-1"))
        #expect(after["after"] as? String == "t-1" && after["where"] as? String == "local" && after["title"] == nil)
        #expect(try keys(WebTabCreate(where_: "local", url: "https://a.test", after: ""))["after"] as? String == "")
        #expect(try keys(WebTabCreate(where_: "local", url: "https://a.test")).keys.sorted() == ["url", "where"])
    }

    /// The strip keeps the open tab inside its window and stays as central as the ends allow.
    @Test func theStripWindowFollowsTheOpenTab() {
        let ids = (1...10).map { "t\($0)" }
        #expect(WebTabStrip.visible(ids, around: "t1", limit: 5) == ["t1", "t2", "t3", "t4", "t5"])
        #expect(WebTabStrip.visible(ids, around: "t5", limit: 5) == ["t3", "t4", "t5", "t6", "t7"])
        #expect(WebTabStrip.visible(ids, around: "t10", limit: 5) == ["t6", "t7", "t8", "t9", "t10"])
        #expect(WebTabStrip.visible(["a", "b"], around: "b", limit: 5) == ["a", "b"])
    }
}

@MainActor
@Suite struct WebLoadedTests {
    /// What loaded means: nothing Nas says. A tab Nas calls live and last opened a minute ago is unloaded on a phone that
    /// has made no web view for it, which is every phone just launched.
    @Test func aFreshLaunchShowsEveryTabUnloaded() throws {
        let store = DomainStores(services: Services(transport: Transport(session: URLSession(configuration: .ephemeral)))).web
        let json = #"{"id":"t-1","workspace_id":"w-1","order":0,"pinned":true,"where":"local","state":"live","loading":false,"url":"https://a.test/","can_back":false,"can_forward":false,"created_by":"user","last_opened_at":"2026-12-19T10:00:00Z","last_used_at":"2026-12-19T10:00:00Z"}"#
        let tab = try ServiceJSON.decoder.decode(WebTab.self, from: Data(json.utf8))
        #expect(store.loadedIds.isEmpty && store.pages.isEmpty)
        #expect(!store.isLoaded(tab))
    }

    /// A web view that exists but has not committed a page is not loaded, and an unloaded one stays that way.
    @Test func aPageIsLoadedOnlyOnceItCommits() {
        let page = WebPageController(space: "w-1", start: URL(string: "https://a.test/")!)
        #expect(!page.committed)
        page.unload()
        #expect(!page.committed)
    }
}

@Suite struct WebAddressEditorTests {
    /// A tap on the pill opens the editor on the page's address; Return commits what was typed and closes it.
    @Test func returnCommitsWhatWasTyped() {
        var editor = WebAddressEditor()
        editor.begin(with: "https://a.test/")
        #expect(editor.isEditing && editor.text == "https://a.test/")
        editor.text = "  piazza.com  "
        #expect(editor.commit() == "piazza.com")
        #expect(!editor.isEditing && editor.text.isEmpty)
    }

    /// A tap elsewhere, typed or not, commits nothing and closes the editor, so the pill shows the host again.
    @Test func aTapOffCommitsNothing() {
        var editor = WebAddressEditor()
        editor.begin(with: "https://a.test/")
        editor.cancel()
        #expect(!editor.isEditing && editor.text.isEmpty)
        editor.begin(with: "https://a.test/")
        editor.text = "typed but not sent"
        editor.cancel()
        #expect(!editor.isEditing && editor.commit() == nil)
    }

    /// Return on a blank field closes it and navigates nowhere.
    @Test func returnOnBlankNavigatesNowhere() {
        var editor = WebAddressEditor()
        editor.begin(with: " ")
        #expect(editor.commit() == nil && !editor.isEditing)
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

/// Rows keep their identity, and the order the list draws, across a tree update that changes another tab.
@Suite struct WebRowIdentityTests {
    @Test func theStripKeepsIdsAcrossAnUpdate() throws {
        let first = try ServiceJSON.decoder.decode(WebTree.self, from: Data(WebTreeTests.tree.utf8))
        let again = try ServiceJSON.decoder.decode(WebTree.self, from: Data(WebTreeTests.tree.replacingOccurrences(of: "\"rev\":600", with: "\"rev\":601").utf8))
        #expect(first.strip(of: .agents).map(\.id) == again.strip(of: .agents).map(\.id))
        #expect(first.tabs == again.tabs)
    }
}

/// The blank tab: what counts as one, what it is called, and the quick links it offers.
@Suite struct WebBlankTests {
    private static func tab(_ id: String, _ workspace: String, url: String?, pinned: Bool = false, order: Int = 0, opened: String? = nil) -> String {
        let address = url.map { "\"url\":\"\($0)\"," } ?? ""
        let last = opened.map { "\"last_opened_at\":\"\($0)\"," } ?? ""
        return #"{"id":"\#(id)","workspace_id":"\#(workspace)","order":\#(order),"pinned":\#(pinned),"where":"local","state":"frozen","loading":false,\#(address)\#(last)"title":"\#(id)","snapshot_version":0,"can_back":false,"can_forward":false,"created_by":"user","created_at":"2026-12-18T05:16:19Z"}"#
    }

    private static func tree(_ tabs: [String]) throws -> WebTree {
        let json = #"{"rev":1,"workspaces":[{"id":"w","name":"Personal","order":0,"created_at":"2026-12-18T05:16:11Z"}],"folders":[],"tabs":[\#(tabs.joined(separator: ","))]}"#
        return try ServiceJSON.decoder.decode(WebTree.self, from: Data(json.utf8))
    }

    @Test func noAddressAndAboutBlankAreBlank() {
        #expect(WebTab.isBlankAddress(nil))
        #expect(WebTab.isBlankAddress(""))
        #expect(WebTab.isBlankAddress("about:blank"))
        #expect(!WebTab.isBlankAddress("https://example.com/"))
    }

    @MainActor @Test func aBlankTabIsCalledABlankTabAndIsNeverLoaded() throws {
        let blank = try #require(try Self.tree([Self.tab("b", "w", url: "about:blank")]).tabs.first)
        #expect(blank.isBlank)
        #expect(blank.name == "Blank page")
        let store = DomainStores(services: Services(transport: Transport(session: URLSession(configuration: .ephemeral)))).web
        #expect(!store.isLoaded(blank))
    }

    @Test func theLinksArePinnedInOrderThenTheMostRecentlyOpened() throws {
        let tree = try Self.tree([
            Self.tab("p2", "w", url: "https://b.example/", pinned: true, order: 1),
            Self.tab("p1", "w", url: "https://a.example/", pinned: true, order: 0),
            Self.tab("old", "w", url: "https://c.example/", order: 2, opened: "2026-12-10T10:00:00Z"),
            Self.tab("new", "w", url: "https://d.example/", order: 3, opened: "2026-12-19T10:00:00Z"),
            Self.tab("never", "w", url: "https://e.example/", order: 4),
            Self.tab("blank", "w", url: "about:blank", order: 5),
            Self.tab("self", "w", url: "https://f.example/", order: 6, opened: "2026-12-20T10:00:00Z"),
        ])
        let page = tree.blankPage(in: "w", excluding: "self")
        #expect(page.pinned.map(\.id) == ["p1", "p2"])
        #expect(page.recent.map(\.id) == ["new", "old", "never"])
        #expect(tree.blankPage(in: "w", excluding: "self", recent: 1).recent.map(\.id) == ["new"])
    }

    @Test func aWorkspaceWithNothingToLinkToIsAnEmptyPage() throws {
        let tree = try Self.tree([Self.tab("blank", "w", url: "about:blank")])
        #expect(tree.blankPage(in: "w", excluding: "blank").isEmpty)
        #expect(tree.blankPage(in: "other", excluding: "blank").isEmpty)
    }
}

/// `tab://` links in messages: the id they carry and the popover area that holds the tab.
@Suite struct TabLinkTests {
    @Test func readsAnAgentLinkAndNothingElse() {
        #expect(AgentLink(href: "agent://career-manager")?.id == "career-manager")
        for href in ["agent://", "agent:///x", "agent://a/b", "tab://t-1", "https://x.com"] { #expect(AgentLink(href: href) == nil) }
    }

    @Test func keepsAnAgentLinkWhenWordingMarkdownLinks() {
        #expect(LinkFormat.normalize("ask [career](agent://career-manager)").contains("(agent://career-manager)"))
    }

    @Test func readsTheTabIdAndNothingElse() {
        #expect(TabLink(href: "tab://t-19eb4da6")?.id == "t-19eb4da6")
        for href in ["tab://", "tab:///x", "tab://a/b", "file:///a", "https://x.com"] { #expect(TabLink(href: href) == nil) }
    }

    @Test func findsTheAreaOfAnAgentsTabAndOfHisOwnAndNilForAGoneOne() throws {
        let tree = try ServiceJSON.decoder.decode(WebTree.self, from: Data(WebTreeTests.tree.utf8))
        #expect(TabLink.area(of: "t-19eb4da6", in: tree) == .agents)
        #expect(TabLink.area(of: "t-0959bd61", in: tree) != nil && TabLink.area(of: "t-0959bd61", in: tree) != .agents)
        #expect(TabLink.area(of: "t-gone", in: tree) == nil)
    }

    /// Nas's schema 4 tree: tab kinds, folders, a gone terminal. The tree still decodes, and only browser tabs are the phone's.
    @Test func readsTabKindsAndKeepsOnlyBrowserTabsInStrips() throws {
        func tab(_ id: String, _ extra: String) -> String {
            #"{"id":"\#(id)","workspace_id":"w-1","order":0,"pinned":false,"where":"box","state":"live","loading":false,"can_back":false,"can_forward":false,"created_by":"user",\#(extra)}"#
        }
        let tabs = [tab("t-web", #""url":"https://a.example","domain":"a.example""#), tab("t-file", #""kind":"file","folder_id":"f-1","path":"file:///var/home/ankur/a.md","title":"a.md","view_state":{"mode":"edit"}"#),
                    tab("t-term", #""kind":"terminal","title":"build","terminal":{"alive":true,"busy":false}"#), tab("t-ended", #""kind":"terminal","title":"old""#).replacingOccurrences(of: #""state":"live""#, with: #""state":"gone""#),
                    tab("t-new", #""kind":"notebook""#)]
        let json = #"{"rev":1,"workspaces":[{"id":"w-1","name":"P","order":0}],"folders":[{"id":"f-1","workspace_id":"w-1","name":"F","order":0}],"tabs":["# + tabs.joined(separator: ",") + "]}"
        let tree = try ServiceJSON.decoder.decode(WebTree.self, from: Data(json.utf8))
        #expect(tree.tabs.map(\.kind) == ["web", "file", "terminal", "terminal", "notebook"])
        #expect(tree.strip(of: .workspace("w-1")).map(\.id) == ["t-web"], "files and terminals are listed, and are not pages of the strip")
        #expect(tree.shown(in: .workspace("w-1")).map(\.id) == ["t-file", "t-web", "t-term", "t-ended"], "a kind this app does not know is left out")
        #expect(TabLink.area(of: "t-web", in: tree) == .workspace("w-1"))
        #expect(TabLink.area(of: "t-file", in: tree) == .workspace("w-1"), "a file tab opens in its workspace's popover")
        #expect(TabLink.area(of: "t-new", in: tree) == nil && TabLink.area(of: "t-nope", in: tree) == nil, "a kind this app does not know is not drawn")
    }

    @Test func aLinkToOneOfHisOwnPagesOpensInItsWorkspace() throws {
        let json = #"{"rev":1,"workspaces":[{"id":"w-1","name":"P","order":0}],"folders":[],"tabs":[{"id":"t-own","workspace_id":"w-1","order":0,"pinned":true,"where":"local","state":"frozen","loading":false,"can_back":false,"can_forward":false,"created_by":"user","url":"https://www.piazza.com/class","title":"Piazza"}]}"#
        let tree = try ServiceJSON.decoder.decode(WebTree.self, from: Data(json.utf8))
        #expect(TabLink.area(of: "t-own", in: tree) == .workspace("w-1"), "a page on his devices is not a closed tab")
    }

    /// A tab of `kind` with `extra` fields, as the box sends it.
    private static func boxTab(_ kind: String, _ extra: String) throws -> WebTab {
        let json = #"{"id":"t-x","workspace_id":"w-1","kind":"\#(kind)","order":0,"pinned":false,"where":"box","state":"live","loading":false,"can_back":false,"can_forward":false,"created_by":"user",\#(extra)}"#
        return try ServiceJSON.decoder.decode(WebTab.self, from: Data(json.utf8))
    }

    @Test func aTabIsNamedByWhatItShowsAndALinkWithoutWordsTakesThePagesTitle() throws {
        let page = try Self.boxTab("web", #""url":"https://www.piazza.com/class/abc","title":"Quiz 7""#)
        #expect(page.name == "piazza.com" && page.detail == "Quiz 7" && page.linkWords == "Quiz 7")
        #expect(try Self.boxTab("web", #""url":"https://school.example/quiz/7","title":"""#).linkWords == "school.example")
        #expect(try Self.boxTab("web", #""url":"about:blank""#).name == "Blank page")
        let file = try Self.boxTab("file", #""path":"file:///var/home/ankur/Documents/gym%20plan.md","title":"renamed on an old desk""#)
        #expect(file.name == "gym plan.md" && file.detail == "~/Documents" && file.linkWords == "gym plan.md", "only a page has a title")
        #expect(file.file?.path == "/var/home/ankur/Documents/gym plan.md")
        #expect(try Self.boxTab("file", #""path":"/var/home/ankur/Documents""#).name == "Documents")
        #expect(try Self.boxTab("new", #""url":"""#).name == "New tab")
    }

    @Test func aTerminalIsNamedByItsCommandThenItsFolder() throws {
        #expect(try Self.boxTab("terminal", #""terminal":{"alive":true,"busy":true,"cwd":"/var/home/ankur/Projects/thaali","command":"npm run dev"}"#).name == "npm run dev")
        #expect(try Self.boxTab("terminal", #""terminal":{"alive":true,"busy":false,"cwd":"/var/home/ankur/Projects/thaali","command":"npm run dev"}"#).name == "thaali")
        #expect(try Self.boxTab("terminal", #""terminal":{"alive":true,"busy":true,"cwd":"/var/home/ankur"}"#).name == "~", "an older box sends no command")
        #expect(try Self.boxTab("terminal", #""terminal":{"alive":true,"busy":false,"cwd":"/"}"#).name == "/")
        #expect(try Self.boxTab("terminal", #""title":"build""#).name == "Terminal", "a name given to it is never used")
    }

    @Test func aPinnedFileOrTerminalTabKnowsWhenItHasLeftItsPin() throws {
        let pinned = #""pinned_path":"/var/home/ankur/Documents""#
        #expect(try Self.boxTab("file", #""path":"file:///var/home/ankur/Documents/a.md""#).hasLeftPin == false, "an unpinned tab has no pin to leave")
        let json = #"{"id":"t-x","workspace_id":"w-1","kind":"file","order":0,"pinned":true,"where":"box","state":"frozen","loading":false,"can_back":false,"can_forward":false,"created_by":"user","path":"file:///var/home/ankur/Documents/a.md",\#(pinned)}"#
        #expect(try ServiceJSON.decoder.decode(WebTab.self, from: Data(json.utf8)).hasLeftPin)
        #expect(try ServiceJSON.decoder.decode(WebTab.self, from: Data(json.replacingOccurrences(of: "/Documents/a.md", with: "/Documents").utf8)).hasLeftPin == false, "a link and a path to one place are the same place")
    }

    @Test func aLinkThatCannotOpenSaysWhy() {
        #expect(LinkFault.agent("old", active: false, listed: true, rosterRead: true)?.words == "Agent retired")
        #expect(LinkFault.agent("nobody", active: false, listed: false, rosterRead: true)?.words == "Agent not found")
        #expect(LinkFault.agent("nobody", active: false, listed: false, rosterRead: false) == nil, "an unread roster is no verdict")
        #expect(LinkFault.agent("on", active: true, listed: true, rosterRead: true) == nil)
        #expect(LinkFault.isUnreachable(URLError(.cannotConnectToHost)) && !LinkFault.isUnreachable(ServiceError(status: 404, type: "not_found", message: "")))
        #expect(LinkFault(kind: .tabClosed).words == "Tab closed" && LinkFault(kind: .unreachable).words == "Can’t reach the box")
    }

    /// An older build keeps the same sentence, minus the link, which is how a `tab://` target degrades there.
    @Test func linkFormatKeepsATabLink() {
        #expect(LinkFormat.normalize("see [Verify](tab://t-1)").contains("(tab://t-1)"))
    }
}
