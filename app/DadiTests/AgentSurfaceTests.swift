import Foundation
import Testing
@testable import Khisso

/// The job ledger, message status, routines and the events that move an agent's state.
struct AgentSurfaceTests {
    private static let agentJSON = #"""
    {"id":"a","name":"a","icon":"graduation-cap","system_prompt":"","parent_agent_id":null,"active":true,
     "running":{"working":true,"waiting_on":null,"job":{"job":7,"requester":null,
       "opened":{"seq":7,"at":"2026-11-16T09:00:00-05:00","content":"book it"},"answer_by":"2026-11-16T09:05:00-05:00",
       "asks":[{"to":"b","seq":8,"answered_seq":null},{"to":"c","seq":9,"answered_seq":10}],"helpers":["task/browser/1"],
       "stored":["Flight"],"told":[],"reminders":["2026-11-16T16:00:00-05:00"],"stopped":null}},
     "presence":{"state":"working","activity":null,"waiting_on":[],"standing":null,"since":"2026-11-16T14:00:02.114Z"},
     "sessions":{"tasks":[]},"created_at":"2026-10-01T00:00:00.000Z","updated_at":"2026-11-16T08:00:00.000Z"}
    """#

    private func agent() throws -> AgentRecord {
        try ServiceJSON.decoder.decode(AgentRecord.self, from: Data(Self.agentJSON.utf8))
    }

    private static func presence(_ state: AgentState, activity: String? = nil, waitingOn: [Presence.Target] = [], since: Date? = nil) -> Presence {
        Presence(state: state, activity: activity, waitingOn: waitingOn, since: since)
    }

    private static let agentB = Presence.Target(kind: .agent, task: nil, helper: nil, status: nil, host: nil, agentId: "b")
    private static let terminal = Presence.Target(kind: .helper, task: "task/terminal/2", helper: "terminal", status: "working", host: nil, agentId: nil)

    @Test func readsTheLedgerWithWholeSecondTimes() throws {
        let job = try #require(agent().running.job)
        #expect(job.opened.seq == 7 && job.asks[1].answeredSeq == 10 && job.reminders.count == 1)
        #expect(job.answerBy == job.opened.at.addingTimeInterval(300))
    }

    @Test func listsTheStaticFactsOnly() throws {
        let agent = try agent()
        let now = agent.updatedAt.addingTimeInterval(13 * 86_400)
        #expect(AgentFacts.facts(agent, parent: nil, now: now).map(\.label) == ["Last active", "Created"])
        let facts = AgentFacts.facts(agent, parent: (id: "b", name: "Bee"), now: now)
        #expect(facts.map(\.label) == ["Reports to", "Last active", "Created"])
        #expect(facts[0].agentId == "b" && facts[1].value == "13d ago")
    }
    @Test func theActivityChipSaysOnlyWorkingOrWaiting() {
        #expect(ActivityChip.label(.working) == "working" && ActivityChip.label(.waiting) == "waiting")
        #expect(ActivityChip.label(.idle) == nil && ActivityChip.label(.stopped) == nil)
    }

    @Test func tilesSayWhatPresenceSays() throws {
        func entry(_ presence: Presence) -> AgentEntry {
            AgentEntry(id: "a", name: "a", icon: "clock", presence: presence, thread: nil)
        }
        #expect(entry(Self.presence(.working, activity: "Reading piazza.com")).line == "Reading piazza.com")
        #expect(entry(Self.presence(.working)).line == "Working")
        #expect(entry(Self.presence(.waiting, activity: "Waiting on a browser helper (piazza.com)")).line == "Waiting")
        #expect(entry(.quiet).line.isEmpty, "an idle agent is in Now only for its unread replies, which its dot shows")
    }

    @Test func wordsRoutineCadenceAndNextRun() throws {
        #expect(RoutineFormat.days(nil) == "Every day" && RoutineFormat.days([.mon, .tue, .wed, .thu, .fri]) == "Weekdays")
        #expect(RoutineFormat.days([.sun, .sat]) == "Weekends" && RoutineFormat.days([.wed, .mon]) == "Mon, Wed")
        #expect(RoutineFormat.time("09:00") == "9:00 AM" && RoutineFormat.time("00:05") == "12:05 AM" && RoutineFormat.time("x") == nil)
        let json = #"{"routines":[{"id":"r","agent_id":"a","title":"T","procedure":"P","at":"09:00","days":["mon"],"next_run_at":"2026-11-23T09:00:00.000Z","last_run_at":"2026-11-16T09:00:00.000Z","last_job_id":null,"active":true,"created_at":"2026-11-01T00:00:00.000Z"},{"id":"r2","agent_id":"a","title":"Ended","procedure":"","at":"10:00","days":null,"next_run_at":"2026-11-17T10:00:00.000Z","last_run_at":null,"active":false}],"reminders":[{"id":"m","agent_id":"a","job_id":null,"note":"N","run_at":"2026-11-16T16:00:00.000Z"}]}"#
        let routines = try ServiceJSON.decoder.decode(Routines.self, from: Data(json.utf8))
        #expect(RoutineFormat.active(routines.routines).map(\.id) == ["r"])
        #expect(RoutineFormat.cadence(routines.routines[0]) == "Mon at 9:00 AM")
        let routine = routines.routines[0]
        #expect(RoutineFormat.runs(routine, now: routine.nextRunAt.addingTimeInterval(-2 * 86_400)).hasPrefix("Next Mon ") && RoutineFormat.runs(routine, now: routine.nextRunAt).hasSuffix("last ran 1 wk ago") == false)
        #expect(RoutineFormat.runs(routine, now: routine.nextRunAt.addingTimeInterval(-86_400 * 8)).contains(","))
    }

    @MainActor @Test func hidesTheRoutinesCardWhenNothingCanBeCancelled() {
        #expect(RoutinesSection.shown(.loading) && RoutinesSection.shown(.failed("x")))
        #expect(!RoutinesSection.shown(.ready(Routines(routines: [], reminders: []))))
        let reminder = Reminder(id: "m", agentId: "a", note: "n", runAt: .now)
        #expect(RoutinesSection.shown(.ready(Routines(routines: [], reminders: [reminder]))))
        #expect(RoutinesSection.count(Routines(routines: [], reminders: [reminder, reminder])) == "2 reminders")
    }

    @Test func leavesLinksReadableAndNonWebLinksPlain() throws {
        let url = try #require(LinkFormat.parseHTTP("https://www.example.com/a/very/long/path/that/keeps/going/on"))
        #expect(LinkFormat.bareLabel(url) == "example.com/a/very/long/path/that/k…" && LinkFormat.bareLabel(url).count == 36)
        #expect(LinkFormat.parseHTTP("mailto:a@b.c") == nil && LinkFormat.parseHTTP("/relative") == nil)
        #expect(LinkFormat.normalize("see https://example.com/x/, ok") == "see [example.com/x](https://example.com/x/), ok")
        #expect(LinkFormat.normalize("[https://example.com](https://example.com)") == "[example.com](https://example.com)")
        #expect(LinkFormat.normalize("[the docs](https://example.com/d)") == "[the docs](https://example.com/d)")
        #expect(LinkFormat.normalize("[mail me](mailto:a@b.c) and [x](/rel)") == "mail me and x")
        #expect(LinkFormat.normalize("`https://example.com`") == "`https://example.com`")
        #expect(LinkFormat.normalize("```\nhttps://example.com\n```") == "```\nhttps://example.com\n```")
        #expect(Agent.preview("go to [the site](https://example.com/p) now") == "go to the site now")
    }

    @Test func readsStatusAndEventsFromTheStream() async throws {
        let lines = AsyncStream<String> { continuation in
            continuation.yield(#"data: {"type":"message","agent_id":"a","from_agent_id":"a","to_agent_id":null,"content":"x","seq":3,"status":"blocked","at":"2026-11-16T16:00:00.000Z"}"#)
            continuation.yield(#"data: {"type":"schedules_changed","at":"2026-11-16T16:00:00.000Z"}"#)
            continuation.finish()
        }
        var got: [HathEvent] = []
        for try await event in HathClient.events(from: lines) { got.append(event) }
        guard case .message(_, let message) = got[0] else { Issue.record("not a message"); return }
        #expect(message.status == .blocked)
        #expect(got[1] == .schedulesChanged)
    }

    @Test func tolerantInstants() {
        #expect(Date.hathInstant("2026-11-16T09:00:00-05:00") != nil && Date.hathInstant("2026-11-16T09:00:00.250Z") != nil)
        #expect(Date.hathInstant("tomorrow") == nil)
    }

    @Test func cancelsAndStopsThroughTheirRoutes() async throws {
        final class Catcher: URLProtocol {
            nonisolated(unsafe) static var seen: [String] = []
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                Catcher.seen.append("\(request.httpMethod!) \(request.url!.path)")
                client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"agent_id":"a","ended_run":true,"job":7,"stopped_tasks":["task/browser/1"],"halt_failed":[{"task":"task/browser/2","error":"nas"}]}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Catcher.self]
        let hath = HathClient(session: URLSession(configuration: configuration))
        try await hath.cancelRoutine("r1")
        try await hath.cancelReminder("m1")
        let result = try await hath.stop(agentId: "a")
        #expect(Catcher.seen == ["DELETE /routines/r1", "DELETE /reminders/m1", "POST /agents/a/stop"])
        #expect(result.endedRun && result.haltFailed.first?.task == "task/browser/2")
    }
}
