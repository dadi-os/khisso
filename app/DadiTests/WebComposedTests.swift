import Foundation
import Testing
@testable import Khisso

/// A composed tab as Nas sends it (`kind: "composed"`, its panes ordinary tabs carrying `composed_in`): decoded strictly,
/// listed as one row, and never arranged from the phone.
@Suite struct WebComposedTests {
    private static func tab(_ id: String, _ extra: String = "") -> String {
        #"{"id":"\#(id)","workspace_id":"w-1","order":0,"pinned":false,"where":"local","state":"frozen","loading":false,"url":"https://\#(id).example/","can_back":false,"can_forward":false,"created_by":"user"\#(extra)}"#
    }

    private static func composed(_ id: String, layout: String, _ extra: String = "") -> String {
        #"{"id":"\#(id)","workspace_id":"w-1","kind":"composed","name":"Desk","order":1,"pinned":false,"where":"box","state":"frozen","loading":false,"url":"","title":"","can_back":false,"can_forward":false,"created_by":"user","layout":\#(layout)\#(extra),"a_field_from_later":{"x":1}}"#
    }

    private static func tree(_ tabs: [String]) throws -> WebTree {
        try ServiceJSON.decoder.decode(WebTree.self, from: Data((#"{"rev":7,"workspaces":[{"id":"w-1","name":"P","order":0}],"folders":[],"tabs":["# + tabs.joined(separator: ",") + "]}").utf8))
    }

    private static func desk(in tree: WebTree) throws -> WebComposed {
        let tab = try #require(tree.tabs.first { $0.id == "t-desk" })
        return try #require(tree.composed(tab))
    }

    private static let nested = #"{"split":"row","sizes":[0.58,0.42],"children":[{"pane":"t-a"},{"split":"column","sizes":[0.5,0.5],"children":[{"pane":"t-b"},{"pane":"t-c"}]}]}"#
    private static func pane(_ id: String, in holder: String = "t-desk") -> String { tab(id, #","composed_in":"\#(holder)""#) }

    @Test func aComposedTabIsOneRowAndItsPanesAreNone() throws {
        let tree = try Self.tree([Self.tab("t-solo"), Self.composed("t-desk", layout: Self.nested), Self.pane("t-a"), Self.pane("t-b"), Self.pane("t-c")])
        #expect(tree.temporary(in: "w-1").map(\.id) == ["t-solo", "t-desk"], "a pane's order is its place in the layout, not a seat in the list")
        #expect(tree.shown(in: .workspace("w-1")).count == 2, "counted once")
        #expect(tree.opens(in: .workspace("w-1")).map(\.id) == ["t-solo", "t-a", "t-b", "t-c"], "what can be put on show: the panes, in reading order")
        #expect(tree.strip(of: .workspace("w-1")).map(\.id) == ["t-solo"], "the workspace's strip does not page through panes")
        let desk = try Self.desk(in: tree)
        #expect(desk.isReadable && desk.panes.map(\.id) == ["t-a", "t-b", "t-c"] && desk.tab.name == "Desk")
        #expect(desk.neighbour(of: "t-a", step: 1)?.id == "t-b" && desk.neighbour(of: "t-c", step: 1) == nil && desk.neighbour(of: "t-a", step: -1) == nil)
        #expect(tree.composed(holding: "t-b")?.id == "t-desk" && tree.composed(holding: "t-solo") == nil)
        #expect(TabLink.area(of: "t-b", in: tree) == .workspace("w-1") && TabLink.area(of: "t-desk", in: tree) == .workspace("w-1"))
    }

    @Test func theLayoutKeyDrawsTheRealArrangement() throws {
        let layout = try ServiceJSON.decoder.decode(WebLayout.self, from: Data(Self.nested.utf8))
        #expect(layout.leaves == ["t-a", "t-b", "t-c"])
        let cells = layout.cells(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(cells.map(\.id) == ["t-a", "t-b", "t-c"])
        #expect(abs(cells[0].frame.width - 58) < 0.001 && cells[0].frame.height == 100, "big on the left")
        #expect(abs(cells[1].frame.minX - 58) < 0.001 && cells[1].frame.height == 50 && cells[2].frame.minY == 50, "two stacked on the right")
        let apart = layout.cells(in: CGRect(x: 0, y: 0, width: 102, height: 102), gap: 2)
        #expect(abs(apart[1].frame.minX - apart[0].frame.maxX - 2) < 0.001 && abs(apart[2].frame.minY - apart[1].frame.maxY - 2) < 0.001)
    }

    @Test func aDividerWithinAHairOfItsPinIsHome() throws {
        func layout(_ left: String) throws -> WebLayout {
            try ServiceJSON.decoder.decode(WebLayout.self, from: Data(Self.nested.replacingOccurrences(of: "0.58,0.42", with: left).utf8))
        }
        let pinned = try layout("0.58,0.42")
        #expect(try pinned.matches(layout("0.583,0.417")) && !pinned.matches(layout("0.6,0.4")))
        let swapped = try ServiceJSON.decoder.decode(WebLayout.self, from: Data(Self.nested.replacingOccurrences(of: "t-b", with: "t-x").replacingOccurrences(of: "t-c", with: "t-b").replacingOccurrences(of: "t-x", with: "t-c").utf8))
        #expect(!pinned.matches(swapped), "the same shares with two panes swapped is another arrangement")
    }

    @Test func aLayoutThatCannotBeReadIsSaidOnTheRowAndNothingSpills() throws {
        let bad = [
            #"{"split":"diagonal","sizes":[0.5,0.5],"children":[{"pane":"t-a"},{"pane":"t-b"}]}"#,
            #"{"split":"row","sizes":[1],"children":[{"pane":"t-a"},{"pane":"t-b"}]}"#,
            #"{"split":"row","sizes":[0.5,0.5],"children":[{"pane":"t-a"}]}"#,
            #"{"panes":["t-a","t-b"]}"#,
            #""side by side""#,
        ]
        for layout in bad {
            let tree = try Self.tree([Self.composed("t-desk", layout: layout), Self.pane("t-a"), Self.pane("t-b")])
            let desk = try Self.desk(in: tree)
            #expect(!desk.isReadable && desk.panes.isEmpty, "\(layout)")
            #expect(tree.temporary(in: "w-1").map(\.id) == ["t-desk"], "the row stays and its panes are no rows: \(layout)")
            #expect(tree.opens(in: .workspace("w-1")).isEmpty)
        }
    }

    @Test func aLayoutThatDoesNotMatchItsPanesIsUnreadable() throws {
        let pair = #"{"split":"row","sizes":[0.5,0.5],"children":[{"pane":"t-a"},{"pane":"t-b"}]}"#
        func desk(_ tabs: [String]) throws -> WebComposed {
            let tree = try Self.tree(tabs)
            #expect(tree.temporary(in: "w-1").allSatisfy { !$0.isPane })
            return try Self.desk(in: tree)
        }
        #expect(try desk([Self.composed("t-desk", layout: pair), Self.pane("t-a"), Self.pane("t-b")]).isReadable)
        #expect(try !desk([Self.composed("t-desk", layout: pair), Self.pane("t-a")]).isReadable, "a leaf with no tab")
        #expect(try !desk([Self.composed("t-desk", layout: pair), Self.pane("t-a"), Self.pane("t-b"), Self.pane("t-c")]).isReadable, "a pane with no leaf")
        #expect(try !desk([Self.composed("t-desk", layout: pair), Self.pane("t-a"), Self.tab("t-b")]).isReadable, "a leaf that is not its pane")
        let twice = #"{"split":"row","sizes":[0.5,0.5],"children":[{"pane":"t-a"},{"pane":"t-a"}]}"#
        #expect(try !desk([Self.composed("t-desk", layout: twice), Self.pane("t-a")]).isReadable)
        let five = #"{"split":"row","sizes":[0.2,0.2,0.2,0.2,0.2],"children":[{"pane":"t-a"},{"pane":"t-b"},{"pane":"t-c"},{"pane":"t-d"},{"pane":"t-e"}]}"#
        #expect(try !desk([Self.composed("t-desk", layout: five)] + ["t-a", "t-b", "t-c", "t-d", "t-e"].map { Self.pane($0) }).isReadable, "five is past the most")
        #expect(try !desk([Self.composed("t-desk", layout: #"{"pane":"t-a"}"#), Self.pane("t-a")]).isReadable, "one pane is no composed tab")
    }

    /// A pane whose composed tab is not in the tree (a read between two of the box's steps) is still no row of its own.
    @Test func aPaneWithoutItsComposedTabIsNotARow() throws {
        let tree = try Self.tree([Self.tab("t-solo"), Self.pane("t-a", in: "t-gone")])
        #expect(tree.shown(in: .workspace("w-1")).map(\.id) == ["t-solo"] && tree.composed(holding: "t-a") == nil)
    }

    /// When a pane leaves and one is left the composed tab ends: the box removes it and the survivor comes back with no
    /// `composed_in`, in its seat. The phone reads the tree again after those events, so the sequence is three trees.
    @Test func whenItEndsAtOnePaneTheSurvivorIsAnOrdinaryRow() throws {
        let pair = #"{"split":"row","sizes":[0.5,0.5],"children":[{"pane":"t-a"},{"pane":"t-b"}]}"#
        let before = try Self.tree([Self.composed("t-desk", layout: pair), Self.pane("t-a"), Self.pane("t-b")])
        #expect(before.shown(in: .workspace("w-1")).map(\.id) == ["t-desk"])
        let after = try Self.tree([Self.tab("t-a"), Self.tab("t-b")])
        #expect(after.shown(in: .workspace("w-1")).map(\.id).sorted() == ["t-a", "t-b"] && after.tabs.allSatisfy { !$0.isPane && !$0.isComposed })
        #expect(after.composed(holding: "t-a") == nil)
    }

    @Test func aNewTabIsPlacedAmongRowsNotPanes() throws {
        let tree = try Self.tree([Self.tab("t-solo"), Self.composed("t-desk", layout: Self.nested), Self.pane("t-a"), Self.pane("t-b"), Self.pane("t-c")])
        let shown = tree.applying([.create(id: "t-new1", workspace: "w-1", url: "about:blank", title: nil, after: nil, pinned: false)])
        #expect(shown.temporary(in: "w-1").map(\.id) == ["t-solo", "t-desk", "t-new1"])
        #expect(shown.tabs.filter(\.isPane).map(\.order) == [0, 0, 0], "no pane is renumbered to make room")
    }

    @Test func thePhoneWritesANameAndNeverALayout() throws {
        let body = try JSONSerialization.jsonObject(with: ServiceJSON.encoder.encode(WebTabPatch(name: "Tidepool desk"))) as? [String: Any]
        #expect(body?.keys.sorted() == ["name"])
        let home = try JSONSerialization.jsonObject(with: ServiceJSON.encoder.encode(WebTabPatch(home: true))) as? [String: Any]
        #expect(home?.keys.sorted() == ["home"])
    }

    @Test func aComposedTabDecodesItsPinnedLayoutAndIgnoresWhatItDoesNotKnow() throws {
        let tree = try Self.tree([Self.composed("t-desk", layout: Self.nested, #","pinned_layout":\#(Self.nested.replacingOccurrences(of: "0.58,0.42", with: "0.5,0.5"))"#), Self.pane("t-a"), Self.pane("t-b"), Self.pane("t-c")])
        let desk = try #require(tree.tabs.first { $0.id == "t-desk" })
        #expect(desk.layout != nil && desk.pinnedLayout != nil && desk.layout != desk.pinnedLayout)
        #expect(desk.isComposed && desk.isShown && desk.isRow && desk.detail == nil)
    }
}

/// The composed tab's own acts, against the stubbed box: each is asked of the whole tab and waits for the box.
@MainActor @Suite(.serialized) struct WebComposedStoreTests {
    /// Kept for the run: a store let go while a write is still answering is read after it is gone.
    private static var kept: [DomainStores] = []

    private func store() async throws -> WebStore {
        WebBox.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let store = DomainStores(services: Services(transport: Transport(session: URLSession(configuration: config)))).web
        await store.load()
        _ = try #require(store.tree)
        return store
    }

    private func composed(_ id: String, in store: WebStore) throws -> WebComposed {
        let tree = try #require(store.tree)
        let tab = try #require(tree.tabs.first { $0.id == id })
        return try #require(tree.composed(tab))
    }

    @Test func theFixtureHoldsANestedOneAPairAndATornOne() async throws {
        let store = try await store()
        #expect(try composed("t-desk", in: store).panes.map(\.kind) == ["file", "web", "terminal"])
        #expect(try composed("t-pair", in: store).panes.map(\.id) == ["t-pair-a", "t-pair-b"])
        #expect(try !composed("t-torn", in: store).isReadable)
        #expect(store.shown(in: .workspace("w-1")).allSatisfy { !$0.isPane })
        #expect(try store.isAway(composed("t-desk", in: store)), "its arrangement has left the pinned one")
        #expect(try store.isLoaded(composed("t-desk", in: store)) && store.runsShell(composed("t-desk", in: store)), "a shell of it runs")
        #expect(try !store.isLoaded(composed("t-pair", in: store)), "two pointers, neither lit")
    }

    @Test func renameUnloadReturnAndDeleteActOnTheWhole() async throws {
        let store = try await store()
        await store.rename(try composed("t-desk", in: store).tab, to: "  Field desk ")
        #expect(try composed("t-desk", in: store).tab.name == "Field desk")
        await store.rename(try composed("t-desk", in: store).tab, to: "   ")
        #expect(try composed("t-desk", in: store).tab.name == "Field desk", "a blank name changes nothing")

        await store.returnHome(try composed("t-desk", in: store))
        let home = try composed("t-desk", in: store)
        #expect(home.layout == home.tab.pinnedLayout && !store.isAway(home) && store.writeProblem == nil)

        await store.unload(home)
        let unloaded = try composed("t-desk", in: store)
        #expect(unloaded.panes.first { $0.isTerminal }?.isGone == true && !store.isLoaded(unloaded), "its shell ended")
        #expect(unloaded.layout == home.layout && unloaded.panes.map(\.id) == home.panes.map(\.id), "unloading moves nothing")

        await store.delete(unloaded)
        let tree = try #require(store.tree)
        #expect(!tree.tabs.contains { $0.id == "t-desk" || $0.composedIn == "t-desk" }, "its panes go with it")
        #expect(store.writeProblem == nil)
    }

    @Test func aShakeTakesARenameBack() async throws {
        WebBox.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let manager = UndoManager()
        let stores = DomainStores(services: Services(transport: Transport(session: URLSession(configuration: config))), undo: UndoLedger(manager: { manager }))
        Self.kept.append(stores)
        let store = stores.web
        await store.load()
        await store.rename(try composed("t-pair", in: store).tab, to: "Kiln and tides")
        #expect(try composed("t-pair", in: store).tab.name == "Kiln and tides")
        manager.undo()
        for _ in 0..<200 where store.tree?.tabs.first(where: { $0.id == "t-pair" })?.name != WebTab.composedName { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(try composed("t-pair", in: store).tab.name == WebTab.composedName)
    }
}
