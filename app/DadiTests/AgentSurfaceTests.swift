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
        Presence(state: state, activity: activity, waitingOn: waitingOn, standing: nil, since: since)
    }

    private static let agentB = Presence.Target(kind: .agent, task: nil, helper: nil, status: nil, host: nil, agentId: "b")
    private static let terminal = Presence.Target(kind: .helper, task: "task/terminal/2", helper: "terminal", status: "working", host: nil, agentId: nil)

    @Test func readsTheLedgerWithWholeSecondTimes() throws {
        let job = try #require(agent().running.job)
        #expect(job.opened.seq == 7 && job.asks[1].answeredSeq == 10 && job.reminders.count == 1)
        #expect(job.answerBy == job.opened.at.addingTimeInterval(300))
    }

    @Test func mapsTheLedgerToCopy() throws {
        let agent = try agent()
        let opened = try #require(agent.running.job).opened.at
        let brief = AgentBrief.of(agent, now: opened.addingTimeInterval(240))
        #expect(brief.tone == .working && brief.ask?.who == "You")
        #expect(brief.answerBy == .init(overdue: false, label: "Answer due in 1m"))
        let late = AgentBrief.of(agent, now: opened.addingTimeInterval(540))
        #expect(late.answerBy == .init(overdue: true, label: "Answer 4m overdue"))
        #expect(agent.running.overdue(at: opened.addingTimeInterval(540)))
        #expect(!agent.running.overdue(at: opened))
    }

    @Test func choosesTheSituationByPriority() throws {
        var agent = try agent()
        let job = try #require(agent.running.job)
        let now = job.opened.at.addingTimeInterval(240)
        #expect(AgentFacts.situation(agent, standing: nil, now: now) == AgentSituation(tone: .live, text: "Working · 4 min"))
        agent.presence = Self.presence(.working, activity: "Reading piazza.com")
        #expect(AgentFacts.situation(agent, standing: nil, now: now).text == "Reading piazza.com · 4 min")
        let overdue = job.opened.at.addingTimeInterval(540)
        #expect(AgentFacts.situation(agent, standing: nil, now: overdue) == AgentSituation(tone: .late, text: "Answer 4m overdue"))
        let asked = Standing(kind: .needsInput, seq: 9, content: "which date?", at: now)
        #expect(AgentFacts.situation(agent, standing: asked, now: overdue) == AgentSituation(tone: .wait, text: "Needs your input"))
        let blocked = Standing(kind: .blocked, seq: 9, content: "no login", at: now)
        #expect(AgentFacts.situation(agent, standing: blocked, now: now).text == "Blocked")
        let stopped = JobLedger(job: 7, requester: nil, opened: job.opened, answerBy: job.answerBy, stopped: .init(at: job.opened.at, by: "ankur"))
        agent.running = .init(working: false, waitingOn: nil, job: stopped)
        agent.presence = Self.presence(.stopped, since: job.opened.at)
        #expect(AgentFacts.situation(agent, standing: nil, now: now) == AgentSituation(tone: .late, text: "Stopped 4 min ago"))
        agent.running = .quiet
        agent.presence = Self.presence(.waiting, activity: "Waiting on b", waitingOn: [Self.agentB], since: now)
        #expect(AgentFacts.situation(agent, standing: nil, now: now).text == "Waiting")
        agent.presence = .quiet
        #expect(AgentFacts.situation(agent, standing: nil, now: now) == AgentSituation(tone: .rest, text: "Idle"))
    }

    @Test func listsOnlyTrueFacts() throws {
        var agent = try agent()
        let job = try #require(agent.running.job)
        let now = job.opened.at.addingTimeInterval(240)
        let names = ["b": "Bee", "c": "Sea"]
        let nameOf: (String) -> String = { names[$0] ?? $0 }
        func labels(_ input: AgentFactsInput) -> [String] { AgentFacts.facts(input).map(\.label) }
        let counts = WakeCounts(toolCalls: 7, messagesSent: 1, messagesReceived: 0)
        let working = AgentFactsInput(agent: agent, counts: counts, nameOf: nameOf, now: now)
        #expect(labels(working) == ["Asked by", "Task", "Answer due", "So far", "Asked Bee", "Asked Sea", "Saved to memory", "Checks back", "Last active", "Created"])
        #expect(AgentFacts.facts(working).first { $0.label == "So far" }?.value == "7 tool calls · 1 message sent")
        let standing = Standing(kind: .blocked, seq: 9, content: "no login\nfor the portal", at: now.addingTimeInterval(-660))
        let blocked = AgentFacts.facts(AgentFactsInput(agent: agent, standing: standing, nameOf: nameOf, now: now))
        #expect(blocked.first == AgentFact(label: "Stuck on", value: "no login for the portal", hint: "11 min ago", wrap: true, long: true))
        agent.running = .quiet
        agent.presence = Self.presence(.waiting, waitingOn: [Self.agentB, Self.terminal], since: now.addingTimeInterval(-120))
        let waiting = AgentFacts.facts(AgentFactsInput(agent: agent, nameOf: nameOf, now: now))
        #expect(waiting.map(\.label) == ["Waiting on", "Last active", "Created"])
        #expect(waiting[0].value == "Bee, a terminal helper" && waiting[0].hint == "for 2 min")
        agent.presence = .quiet
        #expect(labels(AgentFactsInput(agent: agent, nameOf: nameOf, now: now)) == ["Last active", "Created"])
    }

    @Test func wordsHelpersWithoutAddresses() {
        let tasks = [("task/browser/1", "working"), ("task/browser/2", "asking"), ("task/terminal/3", "stopped"), ("task/terminal/4", "asleep")]
        let list = tasks.map { NasTask(task: $0.0, kind: $0.0.contains("browser") ? "browser" : "terminal", owner: "a", purpose: "p", status: $0.1, resource: nil, state: "", lastActivity: .now, activeUrl: nil) }
        #expect(AgentFacts.helperWords(list) == "1 working · 1 asking it · 2 resting")
        #expect(AgentFacts.helperWords([]) == nil)
        #expect(Self.terminal.words(nameOf: { $0 }) == "a terminal helper")
        let browser = Presence.Target(kind: .helper, task: "task/browser/3f2a", helper: "browser", status: "working", host: "piazza.com", agentId: nil)
        #expect(browser.words(nameOf: { $0 }) == "a browser helper (piazza.com)")
        #expect(Self.agentB.words(nameOf: { $0 == "b" ? "Bee" : $0 }) == "Bee")
    }

    @Test func statesComeFromPresence() throws {
        var agent = try agent()
        let job = try #require(agent.running.job)
        let stopped = JobLedger(job: 7, requester: nil, opened: job.opened, answerBy: job.answerBy, stopped: .init(at: job.opened.at, by: "ankur"))
        agent.running = .init(working: false, waitingOn: nil, job: stopped)
        agent.presence = Self.presence(.stopped, since: job.opened.at)
        #expect(AgentBrief.of(agent, now: .now).tone == .stopped && AgentBrief.of(agent, now: .now).answerBy == nil)
        #expect(!agent.running.overdue(at: .now))
        #expect(ActivityLabel.text(.waiting) == "waiting" && ActivityLabel.text(.working) == "working")
        #expect(ActivityLabel.text(.idle) == nil && ActivityLabel.text(.stopped) == nil)
    }

    @Test func theStatusPillSaysOneLine() {
        func presence(_ state: AgentState, _ activity: String?) -> Presence { Presence(state: state, activity: activity, waitingOn: [], standing: nil, since: nil) }
        #expect(ActivityLine.of(presence(.working, "Reading gradescope.com"), thought: nil, overdue: false) == ActivityLine(kind: .working, text: "Reading gradescope.com"))
        #expect(ActivityLine.of(presence(.working, "Thinking"), thought: nil, overdue: false) == ActivityLine(kind: .thinking, text: "Thinking"))
        #expect(ActivityLine.of(presence(.working, "Reading piazza.com"), thought: "Checking the quiz date\nthen the lab", overdue: false) == ActivityLine(kind: .thinking, text: "Checking the quiz date"))
        #expect(ActivityLine.of(presence(.waiting, "Waiting on a browser helper (piazza.com)"), thought: nil, overdue: false) == ActivityLine(kind: .waiting, text: "Waiting"))
        #expect(ActivityLine.of(presence(.stopped, nil), thought: nil, overdue: false)?.text == "Stopped")
        #expect(ActivityLine.of(presence(.working, nil), thought: nil, overdue: true)?.kind == .overdue)
        #expect(ActivityLine.of(.quiet, thought: nil, overdue: false) == nil)
    }

    @Test func tilesSayWhatPresenceAndThoughtSay() throws {
        func entry(_ presence: Presence, thought: String? = nil, overdue: Bool = false) -> AgentEntry {
            AgentEntry(id: "a", name: "a", icon: "clock", presence: presence, thought: thought, overdue: overdue, thread: nil)
        }
        #expect(entry(Self.presence(.working, activity: "Reading piazza.com")).line == "Reading piazza.com")
        #expect(entry(Self.presence(.working, activity: "Reading piazza.com"), thought: "Checking the syllabus").line == "Checking the syllabus")
        #expect(entry(Self.presence(.working)).line == "Working")
        #expect(entry(Self.presence(.working), overdue: true).words == "a, Working, answer overdue")
        #expect(entry(Self.presence(.waiting, activity: "Waiting on a browser helper (piazza.com)")).line == "Waiting")
        #expect(entry(.quiet).line == "Idle")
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
