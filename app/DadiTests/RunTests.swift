import Foundation
import Testing
@testable import Khisso

/// Copies of the example runs in the messages-and-logs design contract.
private enum RunExamples {
    static let running = #"""
    {"run":{"id":"0b6f7d5e-6a0c-4b1e-9a43-2f1d7c3a1001","agent_id":"networking-specialist",      "opened_by":{"id":"7c1e2b9a-3d4f-4e55-8a10-5b2f9e000001","seq":23923,"kind":"message","from_agent_id":null,"to_agent_id":"networking-specialist","content":"I will close the linkedin premium, as for networking, this continues...","created_at":"2026-11-06T03:54:22.551Z","attachments":[]},
      "started_at":"2026-11-06T03:54:22.600Z","ended_at":null,"outcome":"running","error":null,
      "usage":{"calls":14,"input_tokens":52,"output_tokens":21340,"cache_write":188200,"cache_read":940100},
      "counts":{"tool_calls":22,"messages_sent":1,"messages_received":1},"activity_trimmed":false},
     "entries":[
      {"ord":0,"at":"2026-11-06T03:54:22.551Z","type":"message","direction":"received","message":{"id":"7c1e2b9a-3d4f-4e55-8a10-5b2f9e000001","seq":23923,"kind":"message","from_agent_id":null,"to_agent_id":"networking-specialist","content":"I will close the linkedin premium, as for networking, this continues...","created_at":"2026-11-06T03:54:22.551Z","attachments":[]}},
      {"ord":1,"at":"2026-11-06T03:54:25.100Z","type":"turn","usage":{"input_tokens":4,"output_tokens":312,"cache_write":1200,"cache_read":22000},"thinking":"Ankur wants LinkedIn replies drafted and sent...","text":null,
       "calls":[{"id":"toolu_01A","name":"read_file","input":{"path":"/tracker.md"},"log_id":"a1f0c0de-0000-4000-8000-000000000011","result":{"content":"{\"queued\":true,\"running\":false,\"terminated\":false}","is_error":false,"truncated":false,"chars":52}}]},
      {"ord":2,"at":"2026-11-06T03:54:27.777Z","type":"message","direction":"sent","message":{"id":"7c1e2b9a-3d4f-4e55-8a10-5b2f9e000002","seq":23924,"kind":"message","from_agent_id":"networking-specialist","to_agent_id":null,"content":"Got it. I'm going through the LinkedIn backlog now...","created_at":"2026-11-06T03:54:27.777Z","attachments":[]}},
      {"ord":3,"at":"2026-11-06T03:55:02.000Z","type":"turn","usage":{"input_tokens":4,"output_tokens":2100,"cache_write":15200,"cache_read":60700},"thinking":"I should read the tracker first...","text":"Starting with the LinkedIn browser task.",
       "calls":[{"id":"toolu_01B","name":"steer_browser","input":{"id":"task/browser/4fa9b970","message":"Read only..."},"log_id":"a1f0c0de-0000-4000-8000-000000000012","result":null}]}],
     "in_flight":{"step":5,"thinking":"The browser task answered; next I draft the replies.","started_at":"2026-11-06T03:55:02.100Z"}}
    """#

    static let failed = #"""
    {"id":"0b6f7d5e-6a0c-4b1e-9a43-2f1d7c3a1002","agent_id":"efficiency-specialist","opened_by":null,
     "started_at":"2026-11-08T22:00:00.120Z","ended_at":"2026-11-08T22:06:41.900Z","outcome":"failed","error":"prompt reached the 96000-token ceiling",
     "usage":{"calls":31,"input_tokens":120,"output_tokens":64020,"cache_write":910400,"cache_read":2710000},
     "counts":{"tool_calls":44,"messages_sent":0,"messages_received":0},"activity_trimmed":false}
    """#

    static let trimmed = #"""
    {"id":"0b6f7d5e-6a0c-4b1e-9a43-2f1d7c3a1003","agent_id":"finance-specialist",     "opened_by":{"id":"7c1e2b9a-3d4f-4e55-8a10-5b2f9e000003","seq":22641,"kind":"message","from_agent_id":"efficiency-specialist","to_agent_id":"finance-specialist","content":"Review this month's card statements.","created_at":"2026-10-31T00:26:58.495Z","attachments":[]},
     "started_at":"2026-10-31T00:26:58.600Z","ended_at":"2026-10-31T00:41:12.000Z","outcome":"yielded","error":null,
     "usage":{"calls":0,"input_tokens":0,"output_tokens":0,"cache_write":0,"cache_read":0},
     "counts":{"tool_calls":0,"messages_sent":2,"messages_received":1},"activity_trimmed":true}
    """#

    static let reminderOpened = #"""
    {"id":"0b6f7d5e-6a0c-4b1e-9a43-2f1d7c3a1004","agent_id":"networking-specialist",     "opened_by":{"id":"7c1e2b9a-3d4f-4e55-8a10-5b2f9e000004","seq":24101,"kind":"reminder","from_agent_id":"networking-specialist","to_agent_id":"networking-specialist","content":"8:00 AM send: send today's queued rows.","created_at":"2026-11-09T13:00:00.000Z","attachments":[]},
     "started_at":"2026-11-09T13:00:00.050Z","ended_at":"2026-11-09T13:09:30.000Z","outcome":"waiting","error":null,
     "usage":{"calls":9,"input_tokens":36,"output_tokens":9800,"cache_write":70100,"cache_read":402000},
     "counts":{"tool_calls":11,"messages_sent":0,"messages_received":1},"activity_trimmed":false}
    """#

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try ServiceJSON.verbatim.decode(type, from: Data(json.utf8))
    }
}

/// Runs decode from Hath's example payloads, and read in the words the popover uses.
struct RunDecodingTests {
    @Test func decodesARunningRunWithItsStepInFlight() throws {
        let detail = try RunExamples.decode(RunDetail.self, RunExamples.running)
        let run = detail.run
        #expect(run.outcome == .running && run.endedAt == nil)
        #expect(run.counts.toolCalls == 22)
        #expect(detail.inFlight?.step == 5 && detail.inFlight?.thinking.hasPrefix("The browser task") == true)
    }

    @Test func decodesTheOtherExampleRuns() throws {
        let failed = try RunExamples.decode(RunSummary.self, RunExamples.failed)
        #expect(failed.outcome == .failed)
        #expect(failed.error == "prompt reached the 96000-token ceiling")
        let trimmed = try RunExamples.decode(RunSummary.self, RunExamples.trimmed)
        #expect(trimmed.activityTrimmed)
        let reminded = try RunExamples.decode(RunSummary.self, RunExamples.reminderOpened)
        #expect(reminded.outcome == .waiting && reminded.counts.toolCalls == 11)
    }

    @Test func decodesAPage() throws {
        let json = #"{"runs":[\#(RunExamples.trimmed)],"next_before":{"started_at":"2026-10-31T00:26:58.600Z","id":"0b6f7d5e-6a0c-4b1e-9a43-2f1d7c3a1003"}}"#
        #expect(try RunExamples.decode(RunPage.self, json).runs.count == 1)
    }

    @Test func keepsToolInputKeysAsTheAgentWroteThem() throws {
        let detail = try RunExamples.decode(RunDetail.self, RunExamples.running)
        guard case .turn(let turn) = detail.entries[3] else {
            Issue.record("entry 3 is not a turn")
            return
        }
        #expect(turn.calls[0].input.object?["id"]?.string == "task/browser/4fa9b970")
        #expect(turn.calls[0].result == nil && turn.calls[0].logId == "a1f0c0de-0000-4000-8000-000000000012")
    }

    @Test func labelsTheRunButton() throws {
        let running = try RunExamples.decode(RunDetail.self, RunExamples.running).run
        let now = running.startedAt.addingTimeInterval(40)
        #expect(RunFormat.label(running, now: now) == "Working for 40s · 22 tool calls · 1.1M tokens")
        #expect(RunFormat.spoken(running, now: now) == "Working for 40 seconds, 22 tool calls, 1.1 million tokens")
        let failed = try RunExamples.decode(RunSummary.self, RunExamples.failed)
        #expect(RunFormat.label(failed, now: .now) == "Failed after 7m · 44 tool calls · 3.7M tokens")
        let quiet = try RunExamples.decode(RunSummary.self, RunExamples.trimmed)
        #expect(RunFormat.label(quiet, now: .now) == "Worked for 14m")
        #expect([820, 2_440, 24_400, 999_400, 999_600, 1_240_000].map { RunFormat.tokens($0) } == ["820", "2.4k", "24k", "999k", "1M", "1.2M"])
        #expect(RunFormat.tokens(24_400, spoken: true) == "24 thousand")
        let detail = try RunExamples.decode(RunDetail.self, RunExamples.running)
        #expect(RunFormat.toolCalls(detail.run, entries: nil) == 22 && RunFormat.toolCalls(detail.run, entries: detail.entries) == 2)
        let yielded = try RunExamples.decode(RunDetail.self, RunExamples.running.replacingOccurrences(of: #""name":"steer_browser""#, with: #""name":"yield""#))
        #expect(RunFormat.toolCalls(yielded.run, entries: yielded.entries) == 1)
    }

    @Test func measuresHowLongItRan() throws {
        let running = try RunExamples.decode(RunDetail.self, RunExamples.running).run
        let failed = try RunExamples.decode(RunSummary.self, RunExamples.failed)
        #expect(RunFormat.duration(failed, now: .now) == "7m")
        #expect(RunFormat.duration(running, now: running.startedAt.addingTimeInterval(95)) == "2m")
        #expect(RelativeAge.span(12) == "12s" && RelativeAge.span(3900) == "1h 5m")
    }
}

/// An open run shows its entries oldest to newest, with each call's target and its input and result readable.
struct RunEntriesTests {
    private func entries() throws -> [RunEntry] {
        try RunExamples.decode(RunDetail.self, RunExamples.running).entries
    }

    @Test func keepsEntriesOldestToNewest() throws {
        #expect(try entries().map(\.ord) == [0, 1, 2, 3])
    }

    @Test func namesATargetFromTheMostTellingKey() {
        let input = JSONValue.object(["note": .string("x"), "message": .string("later"), "url": .string("  https://a.test/\n  page ")])
        #expect(RunFormat.target(input) == "https://a.test/ page")
        #expect(RunFormat.target(.object(["n": .number(1)])) == "")
        #expect(RunFormat.target(.object(["query": .string(String(repeating: "a", count: 100))])).count == 100, "the row cuts it in the middle")
    }

    @Test func showsInputsAndResultsIndented() {
        #expect(RunFormat.pretty(text: #"{"b":1,"a":[2]}"#) == "{\n  \"a\" : [\n    2\n  ],\n  \"b\" : 1\n}")
        #expect(RunFormat.pretty(text: #"{"cut":"unfinished"#) == #"{"cut":"unfinished"#)
        #expect(RunFormat.pretty(.string("plain words")) == "plain words")
    }
}

/// Every run of the agent sits in its thread after the last message written before it started, whatever started it.
struct ThreadRunPlacementTests {
    private func run(_ id: String, at minute: Int) throws -> RunSummary {
        let at = String(format: "2026-11-08T22:%02d:00.000Z", minute)
        let json = RunExamples.failed
            .replacingOccurrences(of: "0b6f7d5e-6a0c-4b1e-9a43-2f1d7c3a1002", with: id)
            .replacingOccurrences(of: "2026-11-08T22:00:00.120Z", with: at)
        return try RunExamples.decode(RunSummary.self, json)
    }

    private func message(_ seq: Int, at minute: Int) -> DurableMessage {
        DurableMessage(seq: seq, fromAgentId: seq.isMultiple(of: 2) ? "a" : nil, toAgentId: seq.isMultiple(of: 2) ? nil : "a", content: "", kind: .message, createdAt: Date(timeIntervalSince1970: 1_794_175_200 + Double(minute * 60)))
    }

    @Test func placesEachRunAfterTheMessageBeforeItsStart() throws {
        let messages = [message(1, at: 10), message(2, at: 12), message(3, at: 20)]
        let runs = try [run("late", at: 25), run("early", at: 10), run("mid", at: 11), run("before", at: 5)]
        let placed = ThreadRuns.placed(runs, in: messages)
        #expect(placed[1]?.map(\.id) == ["early", "mid"])
        #expect(placed[2] == nil)
        #expect(placed[3]?.map(\.id) == ["late"])
        #expect(!placed.values.joined().contains { $0.id == "before" })
        #expect(ThreadRuns.placed(runs, in: []).isEmpty)
    }
}

/// Stopping a task: what Hath's refusals say, the run events, and where the halt goes.
struct HaltTests {
    @Test func saysARefusedHaltInPlainWords() {
        #expect(TaskSheet.haltSentence(ServiceError(status: 404, type: "task_not_found", message: "x")) == "That task no longer exists.")
        #expect(TaskSheet.haltSentence(ServiceError(status: 409, type: "task_conflict", message: "x")) == "The task changed while stopping it; try again.")
        #expect(TaskSheet.haltSentence(ServiceError(status: 502, type: "bad_gateway", message: "x")) == "Nas did not answer, so the task was not stopped.")
        #expect(TaskSheet.haltSentence(ServiceError(status: 500, type: "other", message: "Hath's words")) == "Hath's words")
    }

    @Test func readsRunEventsWithTheirOutcome() async throws {
        let lines = AsyncStream<String> { continuation in
            continuation.yield(#"data: {"type":"run_started","agent_id":"a","run_id":"w1","at":"2026-11-09T13:00:00.000Z"}"#)
            continuation.yield(#"data: {"type":"run_ended","agent_id":"a","run_id":"w1","outcome":"yielded","at":"2026-11-09T13:01:00.000Z"}"#)
            continuation.yield(#"data: {"type":"run_activity","agent_id":"a","run_id":"w1","counts":{"tool_calls":1,"messages_sent":0,"messages_received":0},"at":"2026-11-09T13:00:30.000Z"}"#)
            continuation.finish()
        }
        var got: [HathEvent] = []
        for try await event in HathClient.events(from: lines) { got.append(event) }
        #expect(got == [
            .runStarted(agentId: "a", runId: "w1"),
            .runEnded(agentId: "a", runId: "w1", outcome: .yielded),
            .runActivity(agentId: "a", runId: "w1"),
        ])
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

/// A tool call's input as label and value rows.
struct RunCopyTests {
    @Test func listsAToolInputAsLabelledValues() {
        let input = JSONValue.object(["file_path": .string("/a.md"), "limit": .number(3), "tags": .array([.string("x")])])
        let fields = RunFormat.fields(input)
        #expect(fields.map(\.label) == ["file path", "limit", "tags"])
        #expect(fields[0].value == "/a.md" && fields[1].value == "3")
        #expect(RunFormat.fields(.null).isEmpty && RunFormat.fields(.string("go")).map(\.value) == ["go"])
    }
}

/// The live thinking of a step in flight: tails stitched append-only, the whole-text contract, resets and the size cap.
struct ThoughtStitcherTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func event(_ step: Int, text: String? = nil, thinking: String? = nil, seq: Int? = nil, reset: Bool = false, run: String = "w") -> RunThought {
        RunThought(runId: run, step: step, at: start, text: text, thinking: thinking, seq: seq, reset: reset)
    }

    @Test func overlappingTailsJoinAtTheLongestOverlap() {
        var held = ThoughtStitcher.next(nil, event(1, text: "Comparing the statement against the budget"))
        held = ThoughtStitcher.next(held, event(1, text: "…the statement against the budget; Spotify renews on the 3rd"))
        #expect(held.text == "Comparing the statement against the budget; Spotify renews on the 3rd")
    }

    @Test func aTailThatDoesNotOverlapIsAppendedAfterAGap() {
        var held = ThoughtStitcher.next(nil, event(1, text: "Reading the course page for the quiz dates"))
        held = ThoughtStitcher.next(held, event(1, text: "…drafting the reply to Ankur now"))
        #expect(held.text == "Reading the course page for the quiz dates … drafting the reply to Ankur now")
    }

    @Test func aRepeatedTailChangesNothing() {
        let first = ThoughtStitcher.next(nil, event(1, text: "Reading the course page for the quiz dates"))
        #expect(ThoughtStitcher.next(first, event(1, text: "…the course page for the quiz dates")).text == first.text)
    }

    @Test func aNewStepARunOrAResetStartsAgain() {
        let held = ThoughtStitcher.next(nil, event(1, text: "Reading the course page for the quiz dates"))
        #expect(ThoughtStitcher.next(held, event(2, text: "Drafting")).text == "Drafting")
        #expect(ThoughtStitcher.next(held, event(1, text: "Again", reset: true)).text == "Again")
        #expect(ThoughtStitcher.next(held, event(1, text: "Other", run: "x")).text == "Other")
    }

    @Test func theWholeTextReplacesWhenNewerAndNeverShrinks() {
        var held = ThoughtStitcher.next(nil, event(1, thinking: "Comparing", seq: 1))
        held = ThoughtStitcher.next(held, event(1, thinking: "Comparing the statement", seq: 2))
        #expect(held.text == "Comparing the statement")
        #expect(ThoughtStitcher.next(held, event(1, thinking: "Comparing the statement and more", seq: 2)).text == "Comparing the statement")
        #expect(ThoughtStitcher.next(held, event(1, thinking: "Comp", seq: 3)).text == "Comparing the statement")
        let seeded = ThoughtStitcher.seeded(nil, runId: "w", step: 4, thinking: "All of it so far", startedAt: start)
        #expect(seeded.text == "All of it so far" && ThoughtStitcher.seeded(seeded, runId: "w", step: 4, thinking: "All", startedAt: start).text == "All of it so far")
    }

    @Test func whatIsHeldIsCappedAtTheNewest32KB() {
        let long = String(repeating: "a", count: ThoughtStitcher.cap) + "the newest words"
        let held = ThoughtStitcher.next(nil, event(1, thinking: long, seq: 1))
        #expect(held.text.count == ThoughtStitcher.cap && held.text.hasSuffix("the newest words"))
    }

    @Test func bothShapesDecodeFromTheStream() throws {
        let tail = #"{"type":"agent_thought","agent_id":"a","run_id":"w","step":2,"text":"…tail","at":"2026-12-01T10:00:00.000Z"}"#
        let whole = #"{"type":"agent_thought","agent_id":"a","run_id":"w","step":2,"text":"…tail","thinking":"all of it","seq":3,"reset":true,"at":"2026-12-01T10:00:00.000Z"}"#
        guard case .agentThought(_, let a) = try ServiceJSON.decoder.decode(HathEvent.self, from: Data(tail.utf8)),
              case .agentThought(_, let b) = try ServiceJSON.decoder.decode(HathEvent.self, from: Data(whole.utf8)) else {
            Issue.record("agent_thought did not decode")
            return
        }
        #expect(a.text == "…tail" && a.thinking == nil && a.seq == nil && !a.reset)
        #expect(b.thinking == "all of it" && b.seq == 3 && b.reset)
    }

    @Test func aTurnSaysHowLongItThought() {
        #expect(RunFormat.thoughtFor(start, start.addingTimeInterval(12)) == "Thought for 12s")
        #expect(RunFormat.thoughtFor(start, start.addingTimeInterval(125)) == "Thought for 2m 5s")
        #expect(RunFormat.thoughtFor(nil, start) == "Thought" && RunFormat.thoughtFor(start, start) == "Thought")
        #expect(RunFormat.thoughtFor(start, start.addingTimeInterval(12), spoken: true) == "Thought for 12 seconds")
    }
}
