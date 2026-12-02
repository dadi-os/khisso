import Foundation
import Testing
@testable import Khisso

/// Examples in the shapes of hath docs/thread-api.md.
private enum WorkExamples {
    static let thread = #"""
    {"items":[
      {"type":"work","id":"work-start","from_at":"2026-12-02T09:00:00.000Z","to_at":"2026-12-02T09:00:05.000Z","active_ms":5000,"tool_calls":1,
       "usage":{"calls":1,"input_tokens":10,"output_tokens":20,"cache_write":30,"cache_read":40},"running":false,"failed":false},
      {"type":"message","message":{"id":"m1","seq":7,"kind":"message","from_agent_id":null,"to_agent_id":"a","content":"hi","created_at":"2026-12-02T09:01:00.000Z"}},
      {"type":"work","id":"work-7","from_at":"2026-12-02T09:01:00.100Z","to_at":null,"active_ms":61000,"tool_calls":6,
       "usage":{"calls":4,"input_tokens":1000,"output_tokens":2000,"cache_write":3000,"cache_read":18000},"running":true,"failed":false}
    ],"next_before":"c1"}
    """#

    static let work = #"""
    {"entries":[
      {"ord":3,"at":"2026-12-02T09:01:02.000Z","type":"message","message":{"id":"r1","seq":8,"kind":"reminder","from_agent_id":"a","to_agent_id":"a","content":"note","created_at":"2026-12-02T09:01:02.000Z"}},
      {"ord":4,"at":"2026-12-02T09:01:05.000Z","type":"turn","usage":{"input_tokens":1,"output_tokens":2,"cache_write":0,"cache_read":3},
       "thinking":"Reading the page.","text":null,
       "calls":[{"id":"c1","name":"read_file","input":{"file_path":"/a.md"},"log_id":null,"result":null}]}
    ],"next_before":3,"in_flight":{"step":5,"thinking":"Now the reply.","started_at":"2026-12-02T09:01:06.000Z"}}
    """#
}

/// The thread and its work blocks decode as Hath serves them, and read in the button's words.
struct WorkDecodingTests {
    @Test func decodesAThreadPageOfMessagesAndBlocks() throws {
        let page = try ServiceJSON.decoder.decode(ThreadPage.self, from: Data(WorkExamples.thread.utf8))
        #expect(page.items.count == 3 && page.nextBefore == "c1")
        guard case .work(let start) = page.items[0], case .message(let message) = page.items[1], case .work(let trailing) = page.items[2] else {
            Issue.record("items out of shape")
            return
        }
        #expect(start.id == WorkBlock.id(after: nil) && start.after == nil && start.toAt != nil)
        #expect(message.seq == 7 && message.fromUser)
        #expect(trailing.id == WorkBlock.id(after: 7) && trailing.after == 7 && trailing.running && trailing.toAt == nil)
        #expect(trailing.usage.total == 24_000 && trailing.toolCalls == 6)
    }

    @Test func decodesABlocksEntriesAndKeepsOtherArrivalsOutOfSight() throws {
        let page = try ServiceJSON.verbatim.decode(WorkPage.self, from: Data(WorkExamples.work.utf8))
        #expect(page.entries.map(\.ord) == [3, 4] && page.nextBefore == 3 && page.inFlight?.step == 5)
        guard case .turn(let turn) = page.entries[1] else { Issue.record("entry 4 is not a turn"); return }
        #expect(turn.calls[0].input.object?["file_path"]?.string == "/a.md" && turn.calls[0].result == nil)
        if case .message = page.entries[0] {} else { Issue.record("entry 3 is not a message") }
    }

    @Test func labelsTheBlockButton() throws {
        let page = try ServiceJSON.decoder.decode(ThreadPage.self, from: Data(WorkExamples.thread.utf8))
        guard case .work(let start) = page.items[0], case .work(let trailing) = page.items[2] else { return }
        let readAt = Date(timeIntervalSince1970: 1_000_000)
        let seconds = WorkFormat.seconds(trailing, readAt: readAt, now: readAt.addingTimeInterval(9))
        #expect(seconds == 70 && WorkFormat.seconds(start, readAt: readAt, now: readAt.addingTimeInterval(9)) == 5)
        #expect(WorkFormat.label(trailing, seconds: seconds) == "Working for 1m · 6 tool calls · 24k tokens")
        #expect(WorkFormat.spoken(trailing, seconds: seconds) == "Working for 1 minute, 6 tool calls, 24 thousand tokens")
        #expect(WorkFormat.label(start, seconds: 5) == "Worked for 5s · 1 tool call · 100 tokens")
        #expect([820, 2_440, 24_400, 999_400, 999_600, 1_240_000].map { WorkFormat.tokens($0) } == ["820", "2.4k", "24k", "999k", "1M", "1.2M"])
    }

    @Test func lastActiveComesFromTheNewestWork() throws {
        let page = try ServiceJSON.decoder.decode(ThreadPage.self, from: Data(WorkExamples.thread.utf8))
        #expect(LastActive(newest: page) == .working)
        let idle = try ServiceJSON.decoder.decode(ThreadPage.self, from: Data(WorkExamples.thread.replacingOccurrences(of: #""to_at":null"#, with: #""to_at":"2026-12-02T09:02:00.000Z""#).replacingOccurrences(of: #""running":true"#, with: #""running":false"#).utf8))
        #expect(LastActive(newest: idle) == .ended(try #require(Date.hathInstant("2026-12-02T09:02:00.000Z"))))
        #expect(LastActive(newest: ThreadPage(items: [], nextBefore: nil)) == .never)
    }

    @Test func readsWorkChangedAndThoughtsFromTheStream() async throws {
        let lines = AsyncStream<String> { continuation in
            continuation.yield(#"data: {"type":"work_changed","agent_id":"a","at":"2026-12-02T09:01:00.000Z"}"#)
            continuation.yield(#"data: {"type":"agent_thought","agent_id":"a","step":2,"text":"…tail","thinking":"All of it","seq":3,"at":"2026-12-02T09:01:00.000Z"}"#)
            continuation.finish()
        }
        var got: [HathEvent] = []
        for try await event in HathClient.events(from: lines) { got.append(event) }
        #expect(got.first == .workChanged(agentId: "a"))
        guard case .agentThought("a", let thought) = got.last else { Issue.record("not a thought"); return }
        #expect(thought.step == 2 && thought.thinking == "All of it" && thought.seq == 3 && !thought.reset)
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

    @Test func aTurnSaysHowLongItThought() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(WorkFormat.thoughtFor(start, start.addingTimeInterval(12)) == "Thought for 12s")
        #expect(WorkFormat.thoughtFor(start, start.addingTimeInterval(125)) == "Thought for 2m 5s")
        #expect(WorkFormat.thoughtFor(nil, start) == "Thought" && WorkFormat.thoughtFor(start, start) == "Thought")
        #expect(WorkFormat.thoughtFor(start, start.addingTimeInterval(12), spoken: true) == "Thought for 12 seconds")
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

    @Test func aBlocksInFlightSetsOrDropsIt() {
        #expect(ThoughtStitcher.seeded(WorkPage.InFlight(step: 4, thinking: "All of it so far", startedAt: start))?.text == "All of it so far")
        #expect(ThoughtStitcher.seeded(nil) == nil)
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

