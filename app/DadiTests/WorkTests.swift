import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Khisso

/// Examples in the shapes of hath docs/thread-api.md.
private enum WorkExamples {
    static let thread = #"""
    {"items":[
      {"type":"work","id":"work-start","from_at":"2026-12-02T09:00:00.000Z","to_at":"2026-12-02T09:00:05.000Z","active_ms":5000,"tool_calls":1,
       "usage":{"calls":1,"input_tokens":10,"output_tokens":20,"cache_write":30,"cache_read":40},"running":false,"failed":false,
       "entries":[{"ord":0,"at":"2026-12-02T09:00:05.000Z","type":"failure"}],"in_flight":null},
      {"type":"message","message":{"id":"m1","seq":7,"kind":"message","from_agent_id":null,"to_agent_id":"a","content":"hi","created_at":"2026-12-02T09:01:00.000Z"}},
      {"type":"work","id":"work-7","from_at":"2026-12-02T09:01:00.100Z","to_at":null,"active_ms":61000,"tool_calls":6,
       "usage":{"calls":4,"input_tokens":1000,"output_tokens":2000,"cache_write":3000,"cache_read":18000},"running":true,"failed":false,
       "entries":[
         {"ord":3,"at":"2026-12-02T09:01:02.000Z","type":"message","message":{"id":"r1","seq":8,"kind":"message","from_agent_id":"b","to_agent_id":"a","content":"note","created_at":"2026-12-02T09:01:02.000Z"}},
         {"ord":4,"at":"2026-12-02T09:01:05.000Z","type":"turn","usage":{"input_tokens":1,"output_tokens":2,"cache_write":0,"cache_read":3},
          "thinking":"Reading the page.","text":null,
          "calls":[{"id":"c1","name":"read_file","input":{"file_path":"/a.md"},"log_id":null,"result":null}]}],
       "in_flight":{"step":5,"thinking":"Now the reply.","started_at":"2026-12-02T09:01:06.000Z"}}
    ],"next_before":"c1"}
    """#

    static func page(_ json: String = thread) throws -> ThreadPage {
        try ServiceJSON.verbatim.decode(ThreadPage.self, from: Data(json.utf8))
    }
}

/// The thread, its blocks and their entries decode as Hath serves them, and read in the pill's words.
struct WorkDecodingTests {
    @Test func decodesAThreadPageOfMessagesBlocksAndTheirEntries() throws {
        let page = try WorkExamples.page()
        #expect(page.items.count == 3 && page.nextBefore == "c1")
        guard case .work(let start) = page.items[0], case .message(let message) = page.items[1], case .work(let trailing) = page.items[2] else {
            Issue.record("items out of shape")
            return
        }
        #expect(start.id == WorkBlock.id(after: nil) && start.after == nil && start.toAt != nil)
        if case .failure = start.entries.first {} else { Issue.record("work-start's entry is not a failure") }
        #expect(message.seq == 7 && message.fromUser)
        #expect(trailing.id == WorkBlock.id(after: 7) && trailing.after == 7 && trailing.running && trailing.toAt == nil)
        #expect(trailing.usage.total == 24_000 && trailing.toolCalls == 6 && page.running?.inFlight?.step == 5)
        #expect(trailing.entries.map(\.ord) == [3, 4])
        guard case .arrival(let arrival) = trailing.entries[0], case .turn(let turn) = trailing.entries[1] else { Issue.record("entries out of shape"); return }
        #expect(arrival.message.fromAgentId == "b" && arrival.message.content == "note")
        #expect(turn.calls[0].input.object?["file_path"]?.string == "/a.md", "tool inputs keep the agent's own keys")
        #expect(turn.thinking == "Reading the page.")
    }

    @Test func labelsTheBlockPill() throws {
        let page = try WorkExamples.page()
        guard case .work(let start) = page.items[0] else { return }
        #expect(WorkFormat.worked(start) == "Worked for 5s" && WorkFormat.facts(start) == " · 1 tool call · 100 tokens")
        #expect(WorkFormat.spoken(start) == "Worked for 5 seconds, 1 tool call, 100 tokens")
        #expect([820, 2_440, 24_400, 999_400, 999_600, 1_240_000].map { WorkFormat.tokens($0) } == ["820", "2.4k", "24k", "999k", "1M", "1.2M"])
        let names = ["b": "Planner"]
        let other = DurableMessage(seq: 1, fromAgentId: "b", toAgentId: "a", content: "x", kind: .message, createdAt: .now)
        let reminder = DurableMessage(seq: 2, fromAgentId: "a", toAgentId: "a", content: "x", kind: .reminder, createdAt: .now)
        #expect(WorkFormat.arrival(other) { names[$0] ?? $0 } == "Planner sent a message" && WorkFormat.arrival(reminder) { $0 } == "Reminder")
    }

    @Test func lastActiveComesFromTheNewestWork() throws {
        let page = try WorkExamples.page()
        #expect(LastActive(newest: page) == .working)
        let idle = try WorkExamples.page(WorkExamples.thread.replacingOccurrences(of: #""to_at":null"#, with: #""to_at":"2026-12-02T09:02:00.000Z""#).replacingOccurrences(of: #""running":true"#, with: #""running":false"#))
        #expect(LastActive(newest: idle) == .ended(try #require(Date.hathInstant("2026-12-02T09:02:00.000Z"))))
        #expect(LastActive(newest: ThreadPage(items: [], nextBefore: nil)) == .never)
    }

    @Test func readsWorkChangedThoughtsAndTheRouterFromTheStream() async throws {
        let lines = AsyncStream<String> { continuation in
            continuation.yield(#"data: {"type":"work_changed","agent_id":"a","at":"2026-12-02T09:01:00.000Z"}"#)
            continuation.yield(#"data: {"type":"router_failed","message":"no agent","at":"2026-12-02T09:01:00.000Z"}"#)
            continuation.yield(#"data: {"type":"agent_thought","agent_id":"a","step":2,"text":"…tail","thinking":"All of it","seq":3,"at":"2026-12-02T09:01:00.000Z"}"#)
            continuation.finish()
        }
        var got: [HathEvent] = []
        for try await event in HathClient.events(from: lines) { got.append(event) }
        #expect(got.first == .workChanged(agentId: "a") && got[1] == .routerFailed(message: "no agent"))
        guard case .agentThought("a", let thought) = got.last else { Issue.record("not a thought"); return }
        #expect(thought.step == 2 && thought.thinking == "All of it" && thought.seq == 3 && !thought.reset)
    }
}

/// Pages of the thread held as hath docs/thread-api.md's Holding pages says: merged by key in the thread's order, a long
/// block's entries joined across pages, the newest page replacing from its lowest ord, and dropped when it lost track.
struct ThreadHistoryTests {
    private func message(_ seq: Int) -> String {
        #"{"type":"message","message":{"id":"m\#(seq)","seq":\#(seq),"kind":"message","from_agent_id":null,"to_agent_id":"a","content":"m\#(seq)","created_at":"2026-12-02T09:00:00.000Z"}}"#
    }

    private func block(_ id: String, _ ords: [Int], running: Bool = false, text: String = "t", flight: Bool = false) -> String {
        let entries = ords.map { #"{"ord":\#($0),"at":"2026-12-02T09:00:00.000Z","type":"turn","thinking":null,"text":"\#(text)\#($0)","calls":[]}"# }.joined(separator: ",")
        let inFlight = flight ? #"{"step":1,"thinking":"x","started_at":"2026-12-02T09:00:00.000Z"}"# : "null"
        return #"{"type":"work","id":"\#(id)","from_at":"2026-12-02T09:00:00.000Z","to_at":null,"active_ms":1,"tool_calls":0,"usage":{"calls":0,"input_tokens":0,"output_tokens":0,"cache_write":0,"cache_read":0},"running":\#(running),"failed":false,"entries":[\#(entries)],"in_flight":\#(inFlight)}"#
    }

    private func page(_ items: [String], next: String?) throws -> ThreadPage {
        try WorkExamples.page(#"{"items":[\#(items.joined(separator: ","))],"next_before":\#(next.map { "\"\($0)\"" } ?? "null")}"#)
    }

    /// The rows of `items`, their words left unparsed.
    private func rows(_ items: [ThreadItem], carried: String? = nil) -> [ThreadRow] {
        ThreadRow.rows(items, carried: carried) { _, _ in [] }
    }

    /// The keys of the rows of `items`, a day's mark as "day".
    private func ids(_ items: [ThreadItem], carried: String? = nil) -> [String] {
        rows(items, carried: carried).map { if case .day = $0 { "day" } else { $0.id } }
    }

    private func entries(_ history: ThreadHistory, _ id: String) -> [Int] {
        history.items.compactMap { if case .work(let block) = $0, block.id == id { block.entries.map(\.ord) } else { nil } }.first ?? []
    }

    @Test func anOlderPageJoinsALongBlockAndGoesBeforeIt() throws {
        let newest = ThreadHistory(try page([block("work-5", [3, 4]), message(6), block("work-6", [0], running: true)], next: "c1"))
        let first = try #require(newest.items.first.flatMap { if case .work(let block) = $0 { block } else { nil } })
        #expect(newest.opensCutOff && newest.isPartial(first))
        let both = newest.older(try page([block("work-start", [0]), message(5), block("work-5", [0, 1, 2])], next: nil))
        #expect(both.items.map(\.id) == ["work-start", "m5", "work-5", "m6", "work-6"])
        #expect(entries(both, "work-5") == [0, 1, 2, 3, 4] && both.nextBefore == nil && !both.opensCutOff)
    }

    @Test func theNewestPageReplacesFromItsLowestOrdAndKeepsOlderPages() throws {
        let held = ThreadHistory(try page([message(6), block("work-6", [0, 1, 2], running: true, flight: true)], next: "c1"))
        let next = ThreadHistory.newest(try page([block("work-6", [2, 3], running: true, text: "u")], next: "c2"), over: held)
        #expect(next.items.map(\.id) == ["m6", "work-6"] && next.nextBefore == "c1", "older pages and their cursor stay")
        #expect(entries(next, "work-6") == [0, 1, 2, 3])
        guard case .work(let block)? = next.items.last, case .turn(let shifted) = block.entries[2] else { Issue.record("no block"); return }
        #expect(shifted.text == "u2" && block.inFlight == nil, "a late row's shifted ord is corrected and in_flight replaced")
    }

    @Test func aNewestPageThatLostTrackDropsWhatIsHeld() throws {
        let held = ThreadHistory(try page([message(6), block("work-6", [0, 1])], next: "c1"))
        let jumped = ThreadHistory.newest(try page([message(9), block("work-9", [0])], next: "c9"), over: held)
        #expect(jumped.items.map(\.id) == ["m9", "work-9"] && jumped.nextBefore == "c9")
        let stillHere = ThreadHistory.newest(try page([block("work-6", [1, 2]), message(7)], next: "c3"), over: held)
        #expect(stillHere.items.map(\.id) == ["m6", "work-6", "m7"] && entries(stillHere, "work-6") == [0, 1, 2])
    }

    @Test func rowsLeaveTheRunningBlockToTheLivePill() throws {
        let history = ThreadHistory(try page([block("work-start", [0]), message(5), block("work-5", [0]), message(6), block("work-6", [0], running: true)], next: nil))
        #expect(ids(history.items) == ["work-start", "day", "m5", "work-5", "m6"])
        #expect(history.running?.id == "work-6")
    }

    @Test func aWaitingAgentKeepsItsLastBlockInTheLivePill() throws {
        let history = ThreadHistory(try page([message(5), block("work-5", [0]), message(6), block("work-6", [0])], next: nil))
        #expect(history.carried(state: .waiting, held: nil)?.id == "work-6", "the block it ended with stays in the pill")
        #expect(ids(history.items, carried: "work-6") == ["day", "m5", "work-5", "m6"], "and is not drawn in the thread")
        #expect(history.carried(state: .idle, held: "work-6") == nil, "at rest the pill lets it go")
        #expect(history.carried(state: .working, held: "work-6")?.id == "work-6", "woken from a wait, the pill carries on before the page says running")
        #expect(history.carried(state: .working, held: nil) == nil, "a block the pill never held stays in the thread")
        let answered = ThreadHistory(try page([message(6), block("work-6", [0]), message(7)], next: nil))
        #expect(answered.carried(state: .waiting, held: "work-6") == nil, "something newer follows it: the pill has no block")
        let running = ThreadHistory(try page([message(6), block("work-6", [0], running: true)], next: nil))
        #expect(running.carried(state: .idle, held: nil)?.id == "work-6")
    }

    @Test func theLandedPillRubsOutItsWordAndTypesItsLine() {
        let frames = Retype.frames(from: "waiting", to: "Worked for 3m · 6 tool calls")
        #expect(frames.prefix(7).map(\.text) == ["waitin", "waiti", "wait", "wai", "wa", "w", ""] && frames.prefix(7).allSatisfy(\.erasing))
        #expect(frames[0].after == Retype.beat && frames[1].after == Retype.erase)
        #expect(frames[7].text == "W" && !frames[7].erasing && frames.last?.text == "Worked for 3m · 6 tool calls")
        let typing = frames.dropFirst(7).reduce(Duration.zero) { $0 + $1.after }
        #expect(typing <= .milliseconds(Retype.typing), "the whole line is typed within the limit")
        #expect(Retype.frames(from: "working", to: "working").isEmpty)
    }

    /// A body unfolds from under its header: the fold reports the shown share of its content's height at the content's
    /// width, and nothing while it holds nothing.
    @MainActor @Test func aFoldIsTheShownShareOfItsContent() {
        let size = { (open: CGFloat) in
            UIHostingController(rootView: Fold(open: open) { Color.clear.frame(width: 120, height: 200) }).sizeThatFits(in: CGSize(width: 300, height: 900))
        }
        #expect(size(0) == CGSize(width: 120, height: 0))
        #expect(size(0.5) == CGSize(width: 120, height: 100))
        #expect(size(1) == CGSize(width: 120, height: 200))
    }

    /// The pill under a cause line far wider than it is exactly as wide as the same pill alone, before and after it has been
    /// opened once: the line above never sets the shut pill's width.
    @MainActor @Test func aShutPillIsItsOwnWidthUnderAWiderCauseLine() {
        let alone = PillWidth(), under = PillWidth()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let host = UIHostingController(rootView: VStack(spacing: 40) {
            PillProbe(width: alone, cause: nil)
            PillProbe(width: under, cause: "Woken by international-student-services-coordination-specialist")
        })
        window.rootViewController = host
        window.makeKeyAndVisible()
        let settle = { for _ in 0..<4 { host.view.setNeedsLayout(); host.view.layoutIfNeeded(); RunLoop.main.run(until: .now.addingTimeInterval(0.1)) } }
        settle()
        #expect(alone.value > 60 && alone.value < 200, "the pill hugs its words")
        #expect(abs(under.value - alone.value) < 0.5, "a wide cause line does not widen the pill")
        under.open = true
        settle()
        #expect(under.value > alone.value + 100, "open, it takes the column")
        under.open = false
        for _ in 0..<3 { settle() }
        #expect(abs(under.value - alone.value) < 0.5, "shut again, it is its own width again")
    }

    @MainActor @Test func theLivePillsTopSaysWhatHathSays() {
        let name = { (id: String) in id == "planner" ? "Planner" : id }
        let browser = Presence.Target(kind: .helper, task: "task/browser/4", helper: "browser", status: "working", host: "cs.example.edu", agentId: nil)
        let other = Presence.Target(kind: .agent, task: nil, helper: nil, status: nil, host: nil, agentId: "planner")
        let waiting = Presence(state: .waiting, activity: "Waiting on planner and a browser helper (cs.example.edu)", waitingOn: [other, browser], since: .now)
        #expect(LiveStatus.head(waiting) == "Waiting on" && LiveStatus.line(waiting) == nil)
        #expect(LiveStatus.rows(waiting, name: name) == [.init(name: "Planner", detail: ""), .init(name: "browser helper", detail: "cs.example.edu · working")])
        let gone = Presence.Target(kind: .helper, task: "task/terminal/2", helper: "terminal", status: nil, host: nil, agentId: nil)
        #expect(LiveStatus.rows(Presence(state: .waiting, activity: nil, waitingOn: [gone], since: nil), name: name) == [.init(name: "terminal helper", detail: "")])
        let watching = Presence(state: .waiting, activity: "Waiting for a reply", waitingOn: [], since: nil)
        #expect(LiveStatus.head(watching) == "Waiting" && LiveStatus.line(watching) == "Waiting for a reply")
        let working = Presence(state: .working, activity: "Reading cs.example.edu", waitingOn: [], since: .now)
        #expect(LiveStatus.head(working) == "Now" && LiveStatus.line(working) == "Reading cs.example.edu" && LiveStatus.rows(working, name: name).isEmpty)
        #expect(LiveStatus.head(Presence(state: .working, activity: nil, waitingOn: [], since: nil)) == "Working")
    }
}

/// An open block's tool calls read their target and their input and result.
struct WorkEntriesTests {
    @Test func namesATargetFromTheMostTellingKey() {
        let input = JSONValue.object(["note": .string("x"), "message": .string("later"), "url": .string("  https://a.test/\n  page ")])
        #expect(WorkFormat.target(input) == "https://a.test/ page")
        #expect(WorkFormat.target(.object(["n": .number(1)])) == "")
        #expect(WorkFormat.target(.object(["query": .string(String(repeating: "a", count: 100))])).count == 100, "the row cuts it in the middle")
    }

    @Test func showsInputsAndResultsIndented() {
        #expect(WorkFormat.pretty(text: #"{"b":1,"a":[2]}"#) == "{\n  \"a\" : [\n    2\n  ],\n  \"b\" : 1\n}")
        #expect(WorkFormat.pretty(text: #"{"cut":"unfinished"#) == #"{"cut":"unfinished"#)
        #expect(WorkFormat.pretty(.string("plain words")) == "plain words")
    }

    @Test func listsAToolInputAsLabelledValues() {
        let input = JSONValue.object(["file_path": .string("/a.md"), "limit": .number(3), "tags": .array([.string("x")])])
        let fields = WorkFormat.fields(input)
        #expect(fields.map(\.label) == ["file path", "limit", "tags"])
        #expect(fields[0].value == "/a.md" && fields[1].value == "3")
        #expect(WorkFormat.fields(.null).isEmpty && WorkFormat.fields(.string("go")).map(\.value) == ["go"])
    }

    @Test func aThoughtDropsTheBlankLinesAroundIt() {
        #expect(ThoughtRow.tidy("\n\nCompare the dates.\nThen plan.\n\n") == "Compare the dates.\nThen plan.")
    }

    /// A block whose first entry is `message`, the agent's work after it.
    private func woken(by message: DurableMessage, ord: Int = 0) throws -> WorkBlock {
        var block = try #require(try WorkExamples.page().items.compactMap { if case .work(let block) = $0 { block } else { nil } }.first)
        block.entries = [.arrival(WorkArrival(ord: ord, at: .now, message: message))]
        return block
    }

    @Test func aBlockSaysWhatWokeIt() throws {
        func arrival(_ kind: MessageKind, from: String? = "statement-helper", title: String? = nil) -> DurableMessage {
            DurableMessage(seq: 1, fromAgentId: from, toAgentId: "a", content: "Pay rent: the note", kind: kind, reminderTitle: title, createdAt: .now)
        }
        #expect(WorkWake.of(try woken(by: arrival(.reminder, title: " Pay rent ")), afterOwner: false)?.header { $0 } == "Pay rent")
        #expect(WorkWake.of(try woken(by: arrival(.reminder)), afterOwner: false)?.header { $0 } == "Reminder")
        #expect(WorkWake.of(try woken(by: arrival(.message)), afterOwner: false)?.header { $0 == "statement-helper" ? "Statements" : $0 } == "Woken by Statements")
        func header(_ kind: MessageKind) throws -> String? { WorkWake.of(try woken(by: arrival(kind, from: nil)), afterOwner: false)?.header { $0 } }
        #expect(try header(.helperResult) == "Helper reported")
        #expect(try header(.toolResult) == "Tool result")
        #expect(try header(.watch) == "Wait timed out")
        #expect(try header(.failure) == "Stopped: Pay rent: the note")
        #expect(WorkWake.of(try woken(by: arrival(.failure, from: nil)), afterOwner: false)?.isFailure == true)
        #expect(WorkWake.of(try woken(by: arrival(.reminder)), afterOwner: false)?.spoken { $0 } == "Reminder: Reminder")
        #expect(WorkWake.of(try woken(by: arrival(.message)), afterOwner: true) == nil, "The owner's message woke it")
        #expect(WorkWake.of(try woken(by: arrival(.message), ord: 3), afterOwner: false) == nil, "its first entries are not read yet")
    }
}

/// The one thought held per agent, as the contract's Live thinking says.
struct ThoughtStitcherTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func event(_ step: Int, _ thinking: String, seq: Int, reset: Bool = false) -> AgentThought {
        AgentThought(step: step, at: start, thinking: thinking, seq: seq, reset: reset)
    }

    @Test func aNewerSeqReplacesAndAnOlderOneDoesNot() {
        var held = ThoughtStitcher.next(nil, event(1, "Reading", seq: 1))
        held = ThoughtStitcher.next(held, event(1, "Reading the page", seq: 2))
        #expect(held.text == "Reading the page")
        held = ThoughtStitcher.next(held, event(1, "Reading", seq: 1))
        #expect(held.text == "Reading the page")
    }

    @Test func anotherStepOrAResetReplaces() {
        let held = ThoughtStitcher.next(nil, event(1, "First step", seq: 9))
        #expect(ThoughtStitcher.next(held, event(2, "Second", seq: 1)).text == "Second")
        #expect(ThoughtStitcher.next(held, event(1, "Again", seq: 1, reset: true)).text == "Again")
    }

    @Test func theRunningBlocksInFlightSetsOrDropsIt() {
        #expect(ThoughtStitcher.seeded(nil, WorkInFlight(step: 4, thinking: "All of it so far", startedAt: start))?.text == "All of it so far")
        #expect(ThoughtStitcher.seeded(ThoughtStitcher.next(nil, event(4, "x", seq: 1)), nil) == nil)
        let further = ThoughtStitcher.next(nil, event(4, "All of it so far and more", seq: 9))
        #expect(ThoughtStitcher.seeded(further, WorkInFlight(step: 4, thinking: "All of it", startedAt: start))?.text == "All of it so far and more")
    }
}

/// Stopping a task: what Hath's refusals say and where the halt goes.
struct HaltTests {
    @Test func saysARefusedHaltInPlainWords() {
        #expect(TaskSheet.haltSentence(ServiceError(status: 404, type: "task_not_found", message: "x")) == "That task no longer exists.")
        #expect(TaskSheet.haltSentence(ServiceError(status: 409, type: "task_conflict", message: "x")) == "The task changed while stopping it; try again.")
        #expect(TaskSheet.haltSentence(ServiceError(status: 502, type: "bad_gateway", message: "x")) == "Nas did not answer, so the task was not stopped.")
        #expect(TaskSheet.haltSentence(ServiceError(status: 500, type: "other", message: "Hath's words")) == "Hath's words")
    }

    @Test func sendsTheTaskAddressAsOnePathSegment() async throws {
        let url = try await Self.haltURL(agentId: "networking-specialist", taskId: "task/browser/4fa9b970")
        #expect(url.absoluteString == "http://hath.dadi/agents/networking-specialist/sessions/task%2Fbrowser%2F4fa9b970/halt")
    }

    /// The URL `haltSession` requests, caught before any network.
    private static func haltURL(agentId: String, taskId: String) async throws -> URL {
        final class Catcher: URLProtocol {
            nonisolated(unsafe) static var url: URL?
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                Catcher.url = request.url
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"task":{}}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Catcher.self]
        try await HathClient(session: URLSession(configuration: configuration)).haltSession(agentId: agentId, taskId: taskId)
        return try #require(Catcher.url)
    }
}

/// A shut pill's measured width, and whether the probe holds it open.
@MainActor @Observable
private final class PillWidth {
    var value: CGFloat = 0
    var open = false
}

/// A block's pill as WorkBlockRow lays it out: the cause line, when there is one, directly above the centred pill.
private struct PillProbe: View {
    let width: PillWidth
    let cause: String?

    var body: some View {
        VStack(spacing: Spacing.x1) {
            if let cause { Text(cause).font(.caption).lineLimit(1) }
            StatusPill(kind: .worked, label: "Worked for 20s", open: width.open, toggle: { width.open.toggle() }) { Text("What it did").frame(height: 80) }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width.value = $0 }
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.x4)
    }
}
