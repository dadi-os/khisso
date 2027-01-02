import Foundation
import Testing
@testable import Khisso

/// The workspace writes that wait for the box, against the stubbed box (``WebBox``), which keeps what is written to it and
/// refuses as Nas does. One at a time, since the stubbed box is one for the process.
@MainActor @Suite(.serialized) struct WebPlacesTests {
    private static let home = "/var/home/ankur"
    private static var kept: [DomainStores] = []

    /// A store over a stubbed box that has just started, its tree read.
    private func store() async throws -> WebStore {
        WebBox.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let store = DomainStores(services: Services(transport: Transport(session: URLSession(configuration: config)))).web
        await store.load()
        _ = try #require(store.tree)
        return store
    }

    private func tab(_ id: String, in store: WebStore) throws -> WebTab { try #require(store.tree?.tabs.first { $0.id == id }) }

    @Test func theListHoldsEveryKindInTheBoxsOrder() async throws {
        let tree = try #require(try await store().tree)
        #expect(tree.pinnedEntries(in: "w-1").map(\.id) == ["t-1", "f-1", "t-3", "f-2", "t-docs", "t-term", "t-desk"], "pinned tabs and folders share one order")
        #expect(tree.tabs(inFolder: "f-1").map(\.id) == ["t-2", "t-file"])
        #expect(tree.temporary(in: "w-1").map(\.kind) == ["web", "web", "web", "new", "terminal", "terminal", "file", "composed", "composed"])
        #expect(tree.strip(of: .workspace("w-1")).allSatisfy { $0.isWeb || $0.isNew }, "files and terminals are not pages of the strip")
        #expect(tree.shown(in: .workspace("w-1")).count == 16, "a composed tab is one row, its panes none")
    }

    @Test func aTabMovesIntoAFolderWhereItIsPinnedAndOutAgain() async throws {
        let store = try await store()
        let folder = try #require(store.tree?.folders.first { $0.id == "f-2" })
        await store.move(try tab("t-4", in: store), into: folder)
        var moved = try tab("t-4", in: store)
        #expect(moved.folderId == "f-2" && moved.pinned && moved.pinnedUrl == moved.url && moved.expiresAt == nil)
        await store.move(moved, into: nil)
        moved = try tab("t-4", in: store)
        #expect(moved.folderId == nil && moved.pinned, "a tab moved out of a folder stays pinned")
        #expect(store.tree?.pinnedEntries(in: "w-1").last?.id == "t-4")
        #expect(store.writeProblem == nil)
    }

    @Test func aNewFolderTakesTheTabItWasMadeFor() async throws {
        let store = try await store()
        await store.createFolder(named: "  Reading ", in: "w-1", holding: try tab("t-5", in: store))
        let made = try #require(store.tree?.folders.first { $0.name == "Reading" })
        #expect(store.tree?.tabs(inFolder: made.id).map(\.id) == ["t-5"])
        await store.delete(made)
        #expect(store.writeProblem == "Couldn’t delete the folder: it still holds tabs." && store.tree?.folders.contains(made) == true)
        await store.rename(made, to: "Later reading")
        #expect(store.tree?.folders.first { $0.id == made.id }?.name == "Later reading" && store.writeProblem == nil)
    }

    @Test func aPageMovesToAnotherWorkspaceAndAFileTabIsRefused() async throws {
        let store = try await store()
        let school = try #require(store.tree?.workspaces.first { $0.id == "w-2" })
        await store.move(try tab("t-5", in: store), to: school)
        #expect(try tab("t-5", in: store).workspaceId == "w-2" && store.writeProblem == nil)
        let before = try #require(store.tree)
        await store.move(try tab("t-docs", in: store), to: school)
        #expect(store.writeProblem?.hasPrefix("Couldn’t move the tab") == true)
        #expect(store.tree?.tabs == before.tabs, "a refused write leaves the list as the box has it")
    }

    @Test func onlyMovingTheTabWritesItsPlaceAndThePinFollowsWhenAsked() async throws {
        let store = try await store()
        var docs = try tab("t-docs", in: store)
        #expect(docs.name == "Receipts" && !docs.hasLeftPin)
        await store.setPlace(of: docs, to: "\(Self.home)/Documents/budget.csv")
        docs = try tab("t-docs", in: store)
        #expect(docs.name == "budget.csv" && docs.hasLeftPin && WebTab.plainPath(docs.pinnedPath) == "\(Self.home)/Documents/Receipts", "the pin stays where it was")
        await store.pinHere(docs)
        #expect(try tab("t-docs", in: store).hasLeftPin == false)
        await store.setPlace(of: docs, to: "\(Self.home)/Photos")
        await store.returnHome(try tab("t-docs", in: store))
        #expect(try tab("t-docs", in: store).name == "budget.csv", "back at the pin")
    }

    @Test func aBusyTerminalRefusesToReturnAndABoxOutOfReachChangesNothing() async throws {
        let store = try await store()
        let before = try #require(store.tree)
        await store.returnHome(try tab("t-term", in: store))
        #expect(store.writeProblem == "Couldn’t return to the pin: a command is running in it.")
        await store.pin(try tab("t-unreachable", in: store), true)
        #expect(store.writeProblem == "Couldn’t pin the tab: the box is out of reach.")
        #expect(store.tree?.tabs == before.tabs && store.tree?.folders == before.folders)
    }

    @Test func aFileOrTerminalTabIsPinnedByTheBoxWithItsBookmark() async throws {
        let store = try await store()
        await store.pin(try tab("t-shell", in: store), true)
        let shell = try tab("t-shell", in: store)
        #expect(shell.pinned && shell.pinnedCwd == Self.home && shell.expiresAt == nil)
        await store.pin(shell, false)
        #expect(try tab("t-shell", in: store).pinned == false && store.tree?.temporary(in: "w-1").first?.id == "t-shell", "an unpinned tab is first among the temporary")
    }

    @Test func aTabThatShowsNothingBecomesAFileTabATerminalOrAPage() async throws {
        let store = try await store()
        let file = try #require(await store.turn(try tab("t-new", in: store), intoFileAt: Self.home))
        #expect(file.id == "t-new" && file.isFile && file.name == "ankur", "a new tab becomes the other kind in place")
        let blank = try tab("t-8", in: store)
        let shell = try #require(await store.turn(blank, intoFileAt: nil))
        #expect(shell.isTerminal && shell.name == "~" && shell.id != "t-8")
        #expect(store.tree?.tabs.contains { $0.id == "t-8" } == false, "the blank page is replaced")
        #expect(store.tree?.temporary(in: "w-1").map(\.id).contains(shell.id) == true)
    }

    @Test func aTabMadeSomethingElseOnAnotherDeviceKeepsItsRowAndLosesItsPageHere() async throws {
        let store = try await store()
        let blank = try tab("t-8", in: store)
        _ = await store.light(blank)
        #expect(store.pages["t-8"] != nil)
        // The desk turns the page into a file tab in place, and a pinned page into a terminal.
        _ = try await store.nas.become("t-8", WebBecome(kind: "file", path: "\(Self.home)/Documents"))
        _ = try await store.nas.become("t-3", WebBecome(kind: "terminal"))
        await store.load()
        let file = try tab("t-8", in: store)
        #expect(file.isFile && file.place == .box && file.order == blank.order && !file.pinned && file.url?.isEmpty != false)
        #expect(store.pages["t-8"] == nil, "the page it was is let go")
        let shell = try tab("t-3", in: store)
        #expect(shell.isTerminal && shell.pinned && shell.pinnedCwd == Self.home && shell.pinnedUrl == nil, "a pinned tab stays pinned, at its new home")
        #expect(store.tree?.pinnedEntries(in: "w-1").map(\.id) == ["t-1", "f-1", "t-3", "f-2", "t-docs", "t-term", "t-desk"], "and stays where it was")
        // A terminal with a command running is not made something else unasked, and an agent's tab never is.
        await #expect(throws: ServiceError.self) { _ = try await store.nas.become("t-term", WebBecome(kind: "file", path: Self.home)) }
        await #expect(throws: ServiceError.self) { _ = try await store.nas.become("t-6", WebBecome(kind: "file", path: Self.home)) }
        WebBox.reset()
    }

    @Test func deletingATerminalWaitsForTheBoxAndAFileIsKeptAsAPinnedTab() async throws {
        let store = try await store()
        await store.deleteBoxTab(try tab("t-term", in: store))
        #expect(store.tree?.tabs.contains { $0.id == "t-term" } == false && store.writeProblem == nil)
        let school = try #require(store.tree?.workspaces.first { $0.id == "w-2" })
        #expect(await store.keep("\(Self.home)/Documents/lease.pdf", named: "lease.pdf", in: school))
        let kept = try #require(store.tree?.pinnedEntries(in: "w-2").last?.tabs.first)
        #expect(kept.isFile && kept.name == "lease.pdf" && kept.pinned && WebTab.plainPath(kept.pinnedPath) == "\(Self.home)/Documents/lease.pdf")
        WebBox.reset()
    }

    @Test func aPinnedPageOpensWhereItWasLeftAndUnloadingLeavesItThere() async throws {
        let store = try await store(undo: UndoManager())
        // Another device leaves the pinned tab somewhere other than its pin.
        _ = try await store.nas.reportLocal("t-2", WebLocalReport(url: "https://left.test/class"))
        await store.load()
        let left = try tab("t-2", in: store)
        #expect(left.pinned && left.pinnedUrl == "https://piazza.com/" && left.url == "https://left.test/class")
        let page = await store.light(left)
        #expect(page.startURL == URL(string: "https://left.test/class"), "it opens where it was left, not at its pin")
        store.unload(left)
        await store.load()
        let unloaded = try tab("t-2", in: store)
        #expect(store.pages["t-2"] == nil && unloaded.url == "https://left.test/class" && unloaded.pinnedUrl == "https://piazza.com/", "unloading sends it nowhere")
        #expect(store.isAway(unloaded), "only Return to pin goes back to the pinned address")
        WebBox.reset()
    }

    @Test func unloadingATerminalEndsItsShellAndOpeningItStartsOneWhereItWasLeft() async throws {
        let store = try await store()
        let shell = try tab("t-term", in: store)
        let left = try #require(shell.terminal?.cwd)
        await store.unloadTerminal(shell)
        let unloaded = try tab("t-term", in: store)
        #expect(unloaded.isGone && unloaded.pinned && unloaded.terminal?.alive == false && unloaded.terminal?.cwd == left && store.writeProblem == nil, "the tab stays, unloaded, at the folder its shell was in")
        #expect(unloaded.detail == "Ended")
        // A terminal whose shell runs is not started again; an unloaded one is, under a new session.
        let running = try tab("t-shell", in: store)
        await store.loadTerminal(running)
        #expect(try tab("t-shell", in: store).terminalId == running.terminalId)
        let ended = try tab("t-ended", in: store)
        await store.loadTerminal(ended)
        let loaded = try tab("t-ended", in: store)
        #expect(!loaded.isGone && loaded.terminalId != ended.terminalId && loaded.terminal?.cwd == ended.terminal?.cwd && store.writeProblem == nil)
        // A page is the phone's own: the box is never asked to unload it.
        await #expect(throws: ServiceError.self) { _ = try await store.nas.unloadTerminal("t-1") }
        WebBox.reset()
    }

    @Test func wordsOnTheBlankPageFindTabsAndAnAddressFindsNothing() async throws {
        let tabs = try await store().shown(in: .workspace("w-1"))
        #expect(WebBlankTab.words(in: " gym plan ") == "gym plan")
        #expect(WebBlankTab.words(in: "piazza.com") == "" && WebBlankTab.words(in: "https://a.example/x y") == "", "an address is not looked for")
        #expect(WebBlankTab.matching(tabs, "GYM").map(\.id) == ["t-file"])
        #expect(WebBlankTab.matching(tabs, "calendar").map(\.id) == ["t-3"], "a page is found by its title or its site")
        #expect(WebBlankTab.matching(tabs, "thaali").map(\.id) == ["t-term"], "a terminal by where it is")
    }

    /// A store whose undo runs through `manager`, as a shake's does through the window's.
    private func store(undo manager: UndoManager) async throws -> WebStore {
        WebBox.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let services = Services(transport: Transport(session: URLSession(configuration: config)))
        let stores = DomainStores(services: services, undo: UndoLedger(manager: { manager }))
        // Kept for the run: a store let go while its outbox is still sending is read after it is gone.
        Self.kept.append(stores)
        let store = stores.web
        await store.load()
        _ = try #require(store.tree)
        return store
    }

    /// Waits until the store's tree answers `done`, for a write an undo started.
    private func settled(_ store: WebStore, _ done: (WebTree) -> Bool) async {
        for _ in 0..<200 where !(store.tree.map(done) ?? false) { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func aDropIsPlannedAsThaaliPlansIt() async throws {
        let tree = try #require(try await store().tree)
        // Within a tier, and across the divider.
        #expect(tree.planDrop(.tab("t-5"), on: .tab("t-4"), .before) == .place(tab: "t-5", pinned: false, folder: nil, index: 0))
        #expect(tree.planDrop(.tab("t-4"), on: .tab("t-3"), .after) == .place(tab: "t-4", pinned: true, folder: nil, index: 3))
        #expect(tree.planDrop(.tab("t-1"), on: .zone(pinned: false), .after) == .place(tab: "t-1", pinned: false, folder: nil, index: 9))
        #expect(tree.planDrop(.tab("t-4"), on: .zone(pinned: true), .after) == .place(tab: "t-4", pinned: true, folder: nil, index: 7))
        // Into a folder: on the folder, or beside a tab inside it.
        #expect(tree.planDrop(.tab("t-4"), on: .folder("f-1"), .after) == .place(tab: "t-4", pinned: true, folder: "f-1", index: 2))
        #expect(tree.planDrop(.tab("t-4"), on: .tab("t-file"), .before) == .place(tab: "t-4", pinned: true, folder: "f-1", index: 1))
        // Out of a folder a tab stays pinned, wherever it is let go.
        #expect(tree.planDrop(.tab("t-2"), on: .zone(pinned: false), .after) == .place(tab: "t-2", pinned: true, folder: nil, index: 7))
        #expect(tree.planDrop(.tab("t-2"), on: .tab("t-4"), .after) == .place(tab: "t-2", pinned: true, folder: nil, index: 7))
        #expect(tree.planDrop(.tab("t-2"), on: .tab("t-1"), .after) == .place(tab: "t-2", pinned: true, folder: nil, index: 1))
        // A tab that shows nothing is never pinned or put in a folder, and moves among the temporary tabs.
        #expect(tree.planDrop(.tab("t-new"), on: .folder("f-1"), .after) == .blocked)
        #expect(tree.planDrop(.tab("t-new"), on: .tab("t-1"), .after) == .blocked)
        #expect(tree.planDrop(.tab("t-new"), on: .tab("t-4"), .before) == .place(tab: "t-new", pinned: false, folder: nil, index: 0))
        // Nothing of its own, another workspace's, an agent's.
        #expect(tree.planDrop(.tab("t-4"), on: .tab("t-4"), .after) == nil)
        #expect(tree.planDrop(.tab("t-4"), on: .tab("t-7"), .after) == .blocked)
        #expect(tree.planDrop(.tab("t-6"), on: .zone(pinned: true), .after) == .blocked)
        // A folder takes a place among the pinned tabs and folders, and nowhere else.
        #expect(tree.planDrop(.folder("f-2"), on: .folder("f-1"), .before) == .placeFolder("f-2", index: 1))
        #expect(tree.planDrop(.folder("f-1"), on: .tab("t-term"), .after) == .placeFolder("f-1", index: 5))
        #expect(tree.planDrop(.folder("f-1"), on: .tab("t-4"), .after) == .blocked)
        #expect(tree.planDrop(.folder("f-1"), on: .tab("t-2"), .after) == nil, "a tab inside a folder is no place for a folder")
        #expect(tree.planDrop(.folder("f-1"), on: .zone(pinned: false), .after) == .blocked)
        #expect(WebDragged(key: WebDragged.folder("f-1").key) == .folder("f-1") && WebDragged(key: "tab:t-1") == .tab("t-1") && WebDragged(key: "x") == nil)
    }

    @Test func aDroppedRowTakesItsPlaceOnTheBoxAndAShakePutsItBack() async throws {
        let manager = UndoManager()
        let store = try await store(undo: manager)
        func plan(_ dragged: WebDragged, _ target: WebDropTarget, _ edge: WebDropEdge) throws -> WebDropPlan { try #require(store.tree?.planDrop(dragged, on: target, edge)) }

        await store.carry(try plan(.tab("t-4"), .tab("t-3"), .before))
        #expect(store.tree?.pinnedEntries(in: "w-1").map(\.id) == ["t-1", "f-1", "t-4", "t-3", "f-2", "t-docs", "t-term", "t-desk"], "across the divider pins it where it was let go")
        let pinnedFour = try tab("t-4", in: store)
        #expect(pinnedFour.pinnedUrl != nil)
        manager.undo()
        await settled(store) { $0.temporary(in: "w-1").first?.id == "t-4" }
        var four = try tab("t-4", in: store)
        #expect(store.tree?.temporary(in: "w-1").first?.id == "t-4" && four.pinned == false, "the undo unpins it to where it was")

        await store.carry(try plan(.tab("t-1"), .tab("t-file"), .before))
        #expect(store.tree?.tabs(inFolder: "f-1").map(\.id) == ["t-2", "t-1", "t-file"])
        #expect(store.writeProblem == nil, "\(store.writeProblem ?? "")")
        await store.carry(try plan(.tab("t-1"), .tab("t-5"), .after))
        var one = try tab("t-1", in: store)
        #expect(one.folderId == nil && one.pinned && store.tree?.pinnedEntries(in: "w-1").last?.id == "t-1")
        #expect(store.writeProblem == nil, "\(store.writeProblem ?? "")")
        await store.carry(try plan(.tab("t-1"), .zone(pinned: false), .after))
        one = try tab("t-1", in: store)
        #expect(store.tree?.temporary(in: "w-1").last?.id == "t-1" && one.pinned == false)
        four = try tab("t-4", in: store)
        #expect(four.pinned == false)
        #expect(store.writeProblem == nil, "\(store.writeProblem ?? "")")

        await store.carry(try plan(.folder("f-2"), .tab("t-3"), .before))
        #expect(store.tree?.pinnedEntries(in: "w-1").map(\.id) == ["f-1", "f-2", "t-3", "t-docs", "t-term", "t-desk"])
        await store.carry(try plan(.folder("f-2"), .zone(pinned: true), .after))
        #expect(store.tree?.pinnedEntries(in: "w-1").last?.id == "f-2" && store.writeProblem == nil)
        #expect(manager.undoActionName == "Move Folder")
        manager.undo()
        await settled(store) { $0.pinnedEntries(in: "w-1").map(\.id) == ["f-1", "f-2", "t-3", "t-docs", "t-term", "t-desk"] }
        #expect(store.tree?.pinnedEntries(in: "w-1").map(\.id) == ["f-1", "f-2", "t-3", "t-docs", "t-term", "t-desk"], "a shake puts the folder back")

        await store.carry(try plan(.tab("t-2"), .tab("t-term"), .after))
        #expect(store.tree?.pinnedEntries(in: "w-1").map(\.id).suffix(3) == ["t-term", "t-2", "t-desk"] && store.tree?.tabs(inFolder: "f-1").map(\.id) == ["t-file"])
        manager.undo()
        await settled(store) { $0.tabs(inFolder: "f-1").first?.id == "t-2" }
        #expect(store.tree?.tabs(inFolder: "f-1").map(\.id) == ["t-2", "t-file"], "a tab dragged out of its folder goes back in at its place")
    }

    @Test func aDeletedPageComesBackInItsFolderOnAShake() async throws {
        let manager = UndoManager()
        let store = try await store(undo: manager)
        store.delete(try tab("t-2", in: store))
        #expect(store.tree?.tabs(inFolder: "f-1").map(\.id) == ["t-file"])
        manager.undo()
        let back = try #require(store.tree?.tabs(inFolder: "f-1").first)
        for _ in 0..<200 where store.outbox.waiting > 0 { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(back.id != "t-file" && back.url?.hasPrefix("https://piazza.com") == true && back.pinned && store.tree?.tabs(inFolder: "f-1").count == 2, "it is first in its folder again")
    }

    @Test func aShakeTakesBackAMoveAPinARenameAndAFileTabsDelete() async throws {
        let manager = UndoManager()
        let store = try await store(undo: manager)
        await store.move(try tab("t-4", in: store), into: try #require(store.tree?.folders.first { $0.id == "f-2" }))
        manager.undo()
        await settled(store) { $0.tabs.first { $0.id == "t-4" }?.folderId == nil && $0.tabs.first { $0.id == "t-4" }?.pinned == false }
        let four = try tab("t-4", in: store)
        #expect(four.folderId == nil && four.pinned == false)

        await store.rename(try #require(store.tree?.folders.first { $0.id == "f-1" }), to: "Classes")
        manager.undo()
        await settled(store) { $0.folders.first { $0.id == "f-1" }?.name == "Course" }
        #expect(store.tree?.folders.first { $0.id == "f-1" }?.name == "Course")

        await store.pin(try tab("t-shell", in: store), true)
        manager.undo()
        await settled(store) { $0.tabs.first { $0.id == "t-shell" }?.pinned == false }
        let shell = try tab("t-shell", in: store)
        #expect(shell.pinned == false)

        let file = try tab("t-file", in: store)
        await store.deleteBoxTab(file)
        #expect(store.tree?.tabs(inFolder: "f-1").contains { $0.isFile } == false)
        manager.undo()
        await settled(store) { $0.tabs(inFolder: "f-1").contains { $0.isFile } }
        let made = try #require(store.tree?.tabs(inFolder: "f-1").first { $0.isFile })
        #expect(made.path == file.path && made.pinned)
    }
}
