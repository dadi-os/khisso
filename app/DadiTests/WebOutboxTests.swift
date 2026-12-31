import Foundation
import Testing
@testable import Khisso

/// A tree of one workspace with tabs `a` (pinned, at its pin), `b` (pinned) and `c`, `d` (not pinned).
private func tree() throws -> WebTree {
    func tab(_ id: String, order: Int, pinned: Bool, pin: String? = nil) -> String {
        #"{"id":"\#(id)","workspace_id":"w-1","order":\#(order),"pinned":\#(pinned),\#(pin.map { #""pinned_url":"\#($0)","# } ?? "")"where":"local","state":"frozen","loading":false,"url":"https://\#(id).test/","can_back":false,"can_forward":false,"created_by":"user"}"#
    }
    let json = #"{"rev":1,"workspaces":[{"id":"w-1","name":"Personal","order":0,"icon":"flask","color":"teal"}],"folders":[],"tabs":["# + [tab("a", order: 0, pinned: true, pin: "https://a.test/"), tab("b", order: 1, pinned: true, pin: "https://b.test/home"), tab("c", order: 0, pinned: false), tab("d", order: 1, pinned: false)].joined(separator: ",") + "]}"
    return try ServiceJSON.decoder.decode(WebTree.self, from: Data(json.utf8))
}

@Suite struct WebChangeTests {
    /// A tab opened here shows at once, where it was asked for, and again applying it adds nothing.
    @Test func aCreatedTabShowsInPlace() throws {
        let made = try tree().applying([.create(id: "t-0a0b0c0d", workspace: "w-1", url: "about:blank", title: nil, after: "c", pinned: false)])
        #expect(made.temporary(in: "w-1").map(\.id) == ["c", "t-0a0b0c0d", "d"])
        let first = try tree().applying([.create(id: "t-1", workspace: "w-1", url: "https://x.test/", title: nil, after: "", pinned: false)])
        #expect(first.temporary(in: "w-1").map(\.id) == ["t-1", "c", "d"])
        let last = try tree().applying([.create(id: "t-1", workspace: "w-1", url: "https://x.test/", title: nil, after: nil, pinned: false)])
        #expect(last.temporary(in: "w-1").map(\.id) == ["c", "d", "t-1"])
        #expect(made.applying([.create(id: "t-0a0b0c0d", workspace: "w-1", url: "about:blank", title: nil, after: "c", pinned: false)]) == made)
    }

    /// A delete takes the tab out; a pin moves it to the end of the pinned and sets its pin; an unpin puts it first among the rest.
    @Test func deletingAndPinning() throws {
        #expect(try tree().applying([.delete(id: "c")]).temporary(in: "w-1").map(\.id) == ["d"])
        let pinned = try tree().applying([.patch(id: "c", WebTabPatch(pinned: true))])
        #expect(pinned.pinnedEntries(in: "w-1").flatMap(\.tabs).map(\.id) == ["a", "b", "c"])
        #expect(pinned.tabs.first { $0.id == "c" }?.pinnedUrl == "https://c.test/")
        let unpinned = try tree().applying([.patch(id: "b", WebTabPatch(pinned: false))])
        #expect(unpinned.temporary(in: "w-1").map(\.id) == ["b", "c", "d"])
        #expect(unpinned.tabs.first { $0.id == "b" }?.pinnedUrl == nil)
    }

    /// A bookmark change moves only the pin, and only for a pinned tab.
    @Test func aBookmarkChangeLeavesThePageAlone() throws {
        let moved = try tree().applying([.patch(id: "a", WebTabPatch(pinnedUrl: "https://a.test/new")), .patch(id: "c", WebTabPatch(pinnedUrl: "https://c.test/new"))])
        #expect(moved.tabs.first { $0.id == "a" }?.pinnedUrl == "https://a.test/new" && moved.tabs.first { $0.id == "a" }?.url == "https://a.test/")
        #expect(moved.tabs.first { $0.id == "c" }?.pinnedUrl == nil)
    }

    /// A page report sets the address the tab shows, and a workspace just named is last among the owner's, under a temporary id.
    @Test func reportsAndNewWorkspaces() throws {
        let moved = try tree().applying([.local(id: "d", WebLocalReport(url: "https://d.test/page", title: "Page", canBack: true))])
        let d = try #require(moved.tabs.first { $0.id == "d" })
        #expect(d.url == "https://d.test/page" && d.title == "Page" && d.canBack && d.domain == "d.test")
        let named = try tree().applying([.newWorkspace(id: "pending-01", name: "School")])
        #expect(named.spaces.map(\.name) == ["Personal", "School"] && named.spaces.last?.isPending == true)
    }

    /// Nas's icon and colour on a workspace are not read: a workspace is a name and a place.
    @Test func aWorkspaceIsOnlyANameAndAPlace() throws {
        let personal = try #require(try tree().workspaces.first)
        #expect(personal.name == "Personal" && personal.order == 0)
    }

    /// A minted tab id is `t-` and eight lowercase hex digits, the shape Nas takes.
    @Test func mintedIdsHaveNasShape() {
        for _ in 0..<50 { #expect(WebTab.mintId().wholeMatch(of: /t-[0-9a-f]{8}/) != nil) }
    }

    /// A change survives the file it is kept in.
    @Test func changesRoundTripThroughJSON() throws {
        let changes: [WebChange] = [.create(id: "t-1", workspace: "w-1", url: "https://a.test/", title: "A", after: "", pinned: true), .delete(id: "t-2"), .patch(id: "t-3", WebTabPatch(pinned: true, pinnedUrl: "https://a.test/")), .local(id: "t-4", WebLocalReport(url: "https://a.test/")), .opened(id: "t-5"), .newWorkspace(id: "pending-1", name: "School")]
        #expect(try JSONDecoder().decode([WebChange].self, from: JSONEncoder().encode(changes)) == changes)
    }
}

@Suite struct WebPinTests {
    /// A pinned tab is away when the page it is on is not its pin; a tab with no pin recorded, or not pinned, never is.
    @Test func awayMeansOffThePin() throws {
        let a = try #require(try tree().tabs.first { $0.id == "a" })
        let b = try #require(try tree().tabs.first { $0.id == "b" })
        let c = try #require(try tree().tabs.first { $0.id == "c" })
        #expect(!a.isAway(at: "https://a.test/"))
        #expect(a.isAway(at: "https://a.test/elsewhere"))
        #expect(b.isAway(at: "https://b.test/"))
        #expect(!b.isAway(at: "about:blank") && !b.isAway(at: nil))
        #expect(!c.isAway(at: "https://other.test/"))
    }

    /// An address as a short phrase.
    @MainActor @Test func wordsDropSchemeWwwAndSlash() {
        #expect(WebStore.words("https://www.piazza.com/class/") == "piazza.com/class")
        #expect(WebStore.words("https://mail.google.com/") == "mail.google.com")
    }
}

@MainActor
@Suite struct WebOutboxTests {
    /// Records what was sent; `failures` are thrown for the next sends, in order.
    @MainActor final class Wire {
        var sent: [WebChange] = []
        var failures: [Error] = []
        var waits: [Duration] = []

        func send(_ change: WebChange) async throws {
            if !failures.isEmpty { throw failures.removeFirst() }
            sent.append(change)
        }
    }

    private func outbox(_ wire: Wire, file: URL? = nil) -> WebOutbox {
        WebOutbox(file: file, send: { try await wire.send($0) }, sleep: { wire.waits.append($0) })
    }

    private func settle(_ outbox: WebOutbox) async {
        await withCheckedContinuation { continuation in
            outbox.onSettled = { continuation.resume() }
            outbox.resume()
        }
    }

    /// Changes go in the order they were made, and a quick run of page reports for one tab is one request.
    @Test func sendsInOrderAndMergesReports() async {
        let wire = Wire()
        let queue = outbox(wire)
        queue.enqueue(.create(id: "t-1", workspace: "w-1", url: "about:blank", title: nil, after: nil, pinned: false))
        queue.enqueue(.local(id: "t-1", WebLocalReport(url: "https://a.test/")))
        queue.enqueue(.local(id: "t-1", WebLocalReport(title: "A")))
        await settle(queue)
        #expect(wire.sent.count == 2)
        #expect(wire.sent.last == .local(id: "t-1", WebLocalReport(url: "https://a.test/", title: "A")))
    }

    /// A tab gone already is a delete that is done: a 404 counts as sent and nothing is reported.
    @Test func aGoneTabIsSent() async {
        let wire = Wire()
        wire.failures = [ServiceError(status: 404, type: "not_found", message: "gone")]
        let queue = outbox(wire)
        var failed = false
        queue.onFailed = { _, _ in failed = true }
        queue.enqueue(.delete(id: "t-1"))
        await settle(queue)
        #expect(!failed && queue.waiting == 0)
    }

    /// A tab made a file, a terminal or a page on the box in place, from another device, has no page of this phone left to
    /// report: the box's refusal of the report counts as sent. Any other change it refuses is still told.
    @Test func aReportForATabThatIsNoLongerAPageIsDropped() async {
        let wire = Wire()
        let refusal = ServiceError(status: 409, type: "tab_not_local", message: "tab t-1 runs on the box; this is for local tabs")
        wire.failures = [refusal, refusal]
        let queue = outbox(wire)
        var failed: [String] = []
        queue.onFailed = { label, _ in failed.append(label) }
        queue.enqueue(.local(id: "t-1", WebLocalReport(url: "https://a.test/")))
        await settle(queue)
        #expect(failed.isEmpty && queue.waiting == 0 && queue.failedLabel == nil)
        queue.enqueue(.patch(id: "t-1", WebTabPatch(pinned: true)))
        await settle(queue)
        #expect(failed.count == 1 && queue.failedLabel != nil)
    }

    /// A box out of reach is waited for with growing, bounded pauses, and the change is sent once it answers.
    @Test func retriesWithBoundedBackoff() async {
        let wire = Wire()
        wire.failures = Array(repeating: ServiceError(status: 503, type: "web_unavailable", message: "down"), count: 3)
        let queue = outbox(wire)
        var retrying = 0
        queue.onRetrying = { retrying += 1 }
        queue.enqueue(.opened(id: "t-1"))
        await settle(queue)
        #expect(wire.sent == [.opened(id: "t-1")] && retrying == 3)
        #expect(wire.waits == [.seconds(1), .seconds(2), .seconds(4)])
        #expect(WebOutbox.backoff(9) == .seconds(15))
    }

    /// A refusal is final: it is reported with what it was, stays queued for Retry, and the changes behind it still go.
    @Test func aRefusalGivesUpAndRetryTriesAgain() async {
        let wire = Wire()
        wire.failures = [ServiceError(status: 400, type: "invalid_url", message: "no")]
        let queue = outbox(wire)
        var reported: String?
        queue.onFailed = { label, _ in reported = label }
        queue.enqueue(.patch(id: "t-1", WebTabPatch(pinnedUrl: "x")))
        queue.enqueue(.opened(id: "t-2"))
        await settle(queue)
        #expect(reported == "update the pinned tab" && queue.failedLabel == "update the pinned tab")
        #expect(wire.sent == [.opened(id: "t-2")])
        queue.retry()
        await settle(queue)
        #expect(wire.sent.count == 2 && queue.failedLabel == nil)
    }

    /// Deleting a tab whose create never left leaves nothing to tell the box.
    @Test func deletingAnUnsentTabSendsNothing() async {
        let wire = Wire()
        let queue = outbox(wire)
        queue.enqueue(.opened(id: "t-0"))
        queue.enqueue(.create(id: "t-1", workspace: "w-1", url: "about:blank", title: nil, after: nil, pinned: false))
        queue.enqueue(.local(id: "t-1", WebLocalReport(url: "https://a.test/")))
        queue.enqueue(.delete(id: "t-1"))
        await settle(queue)
        #expect(wire.sent == [.opened(id: "t-0")])
    }

    /// A delete still waiting is taken back by Undo; one that was sent is not.
    @Test func undoTakesBackAWaitingDelete() async {
        let wire = Wire()
        wire.failures = [ServiceError(status: 503, type: "x", message: "down")]
        let queue = outbox(wire)
        queue.enqueue(.opened(id: "t-0"))
        queue.enqueue(.delete(id: "t-1"))
        #expect(queue.cancelDelete("t-1"))
        #expect(!queue.cancelDelete("t-9"))
        await settle(queue)
        #expect(wire.sent == [.opened(id: "t-0")])
    }

    /// What was waiting when the app ended is sent by the next run.
    @Test func survivesARestart() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "web-outbox-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let down = Wire()
        down.failures = Array(repeating: ServiceError(status: 400, type: "x", message: "refused"), count: 1)
        let first = outbox(down, file: file)
        first.enqueue(.newWorkspace(id: "pending-1", name: "School"))
        await Task.yield()
        let up = Wire()
        let second = outbox(up, file: file)
        await settle(second)
        #expect(up.sent == [.newWorkspace(id: "pending-1", name: "School")])
    }

    /// A created tab or workspace that gave up stays on screen to be retried or discarded; a patch that gave up does not.
    @Test func whatGaveUpAndWasMadeStaysShown() async {
        let wire = Wire()
        wire.failures = [ServiceError(status: 400, type: "x", message: "no"), ServiceError(status: 400, type: "x", message: "no")]
        let queue = outbox(wire)
        queue.enqueue(.newWorkspace(id: "pending-1", name: "School"))
        queue.enqueue(.patch(id: "t-1", WebTabPatch(pinned: true)))
        await settle(queue)
        #expect(queue.shown == [.newWorkspace(id: "pending-1", name: "School")])
        #expect(queue.failedWorkspaces == ["pending-1"])
        queue.discard(workspace: "pending-1")
        #expect(queue.shown.isEmpty)
    }
}

@Suite struct WebAddressTests {
    private func go(_ text: String) -> String? { WebProfile.destination(for: text)?.absoluteString }

    /// What the address field does with what was typed: an address goes there, anything else is a Google search.
    @Test func readsAddressesAndSearches() {
        #expect(go("https://piazza.com/class") == "https://piazza.com/class")
        #expect(go("piazza.com/class") == "https://piazza.com/class")
        #expect(go("piazza") == "https://www.google.com/search?q=piazza")
        #expect(go("best pizza near me") == "https://www.google.com/search?q=best%20pizza%20near%20me")
        #expect(go("a.b is a test") == "https://www.google.com/search?q=a.b%20is%20a%20test")
        #expect(go("  ") == nil)
    }

    /// A host on this machine or network is plain http; a host with a port is not mistaken for a scheme.
    @Test func privateHostsUseHttp() {
        #expect(go("localhost:3000/app") == "http://localhost:3000/app")
        #expect(go("192.168.1.5") == "http://192.168.1.5")
        #expect(go("nas.dadi/web") == "http://nas.dadi/web")
        #expect(go("example.com:8443/x") == "https://example.com:8443/x")
    }

    /// A scheme this browser does not open is searched for, not run.
    @Test func unknownSchemesAreSearches() {
        #expect(go("javascript:alert(1)")?.hasPrefix("https://www.google.com/search") == true)
    }
}

@Suite struct WebIconToneTests {
    private func pixels(_ count: Int, _ rgba: [UInt8]) -> [UInt8] { (0..<count).flatMap { _ in rgba } }

    /// A black mark on a clear ground is dark and needs a light tile in dark mode; a coloured one, a light one and a filled square
    /// do not.
    @Test func onlyADarkGlyphOnClearIsDark() {
        let clear: [UInt8] = [0, 0, 0, 0]
        let black: [UInt8] = [10, 10, 10, 255]
        #expect(WebIconCache.isDarkGlyph(pixels(60, clear) + pixels(40, black)))
        #expect(!WebIconCache.isDarkGlyph(pixels(60, clear) + pixels(40, [230, 80, 40, 255])))
        #expect(!WebIconCache.isDarkGlyph(pixels(60, clear) + pixels(40, [250, 250, 250, 255])))
        #expect(!WebIconCache.isDarkGlyph(pixels(100, black)))
        #expect(!WebIconCache.isDarkGlyph(pixels(100, clear)))
    }
}
