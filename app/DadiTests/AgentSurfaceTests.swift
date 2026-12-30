import Foundation
import Testing
@testable import Khisso

/// The agent record, reminders and the events that move an agent's state.
struct AgentSurfaceTests {
    private static let agentJSON = #"""
    {"id":"a","name":"a","system_prompt":"","parent_agent_id":null,"active":true,
     "presence":{"state":"working","activity":null,"waiting_on":[],"since":"2026-11-16T14:00:02.114Z"},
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

    @Test func listsTheStaticFactsOnly() throws {
        let agent = try agent()
        let now = agent.updatedAt.addingTimeInterval(13 * 86_400)
        #expect(AgentFacts.facts(agent, parent: nil, lastActive: .never, now: now).map(\.label) == ["Last active", "Created"])
        let facts = AgentFacts.facts(agent, parent: (id: "b", name: "Bee"), lastActive: .ended(agent.updatedAt), now: now)
        #expect(facts.map(\.label) == ["Reports to", "Last active", "Created"])
        #expect(facts[0].agentId == "b" && facts[1].value == "13d ago")
        #expect([LastActive.reading, .failed, .never, .working].map { AgentFacts.lastActiveText($0, now: now) } == ["—", "Unknown", "Never", "Working now"])
    }
    @Test func theLivePillSaysOnlyWorkingOrWaitingAndStaysWhileItsBlockRuns() {
        #expect(ThreadFloat.kind(state: .working, running: false) == .working)
        #expect(ThreadFloat.kind(state: .waiting, running: false) == .waiting)
        #expect(ThreadFloat.kind(state: .waiting, running: true) == .waiting, "waiting is the same pill, whatever the page still says")
        #expect(ThreadFloat.kind(state: .idle, running: false) == nil)
        #expect(ThreadFloat.kind(state: .idle, running: true) == .working, "presence went idle before the newest page")
        #expect(ThreadFloat.word(.working) == "working" && ThreadFloat.word(.waiting) == "waiting")
    }

    private func entry(_ presence: Presence, unread: Int = 0) throws -> AgentEntry {
        let body = #"{"agent_id":"a","agent_name":"a","last_message":"hi there","last_at":"2026-11-09T14:00:00-05:00","from_user":false,"unread":\#(unread),"read_seq":null}"#
        let thread = try ServiceJSON.decoder.decode(ThreadSummary.self, from: Data(body.utf8))
        return AgentEntry(id: "a", name: "a", presence: presence, thread: thread)
    }

    @Test func rowsSayWhatPresenceSays() throws {
        #expect(try entry(Self.presence(.working, activity: "Reading piazza.com")).doing == "Reading piazza.com")
        #expect(try entry(Self.presence(.working)).doing == "Working")
        #expect(try entry(Self.presence(.waiting)).doing == "Waiting" && entry(.quiet).doing == nil)
        #expect(try entry(Self.presence(.working)).isBusy && !entry(Self.presence(.working)).isPinned, "working pins nothing")
        #expect(try !entry(.quiet).isBusy && !entry(Self.presence(.working)).isPinned)
    }

    @Test func onlyUnreadPinsWhateverTheState() throws {
        for state in [AgentState.idle, .working, .waiting] {
            #expect(try entry(Self.presence(state), unread: 1).isPinned)
            #expect(try !entry(Self.presence(state), unread: 0).isPinned)
        }
    }

    @Test func voiceOverHearsStateAndUnreadCount() throws {
        #expect(try entry(Self.presence(.working, activity: "Reading piazza.com"), unread: 3).spoken == "Working, Reading piazza.com, 3 unread replies")
        #expect(try entry(Self.presence(.waiting), unread: 1).spoken == "Waiting, 1 unread reply")
        #expect(try entry(.quiet, unread: 2).spoken == "2 unread replies")
        #expect(try entry(Self.presence(.working)).spoken == "Working")
        #expect(try entry(.quiet).spoken.hasSuffix("hi there"), "at rest with nothing unread it reads when and what it last wrote")
    }

    @Test func theUnreadBubbleCountsToNinetyNineThenPlus() {
        #expect([1, 9, 10, 99, 100, 250].map(UnreadBubble.label) == ["1", "9", "10", "99", "99+", "99+"])
    }

    @Test func wordsAReminderAndHowItRepeats() throws {
        #expect(ReminderFormat.days(nil) == "Daily" && ReminderFormat.days([.mon, .tue, .wed, .thu, .fri]) == "Weekdays")
        #expect(ReminderFormat.days([.sun, .sat]) == "Weekends" && ReminderFormat.days([.wed, .mon]) == "Mon, Wed")
        #expect(ReminderFormat.time("09:00") == "9:00 AM" && ReminderFormat.time("00:05") == "12:05 AM" && ReminderFormat.time("x") == nil)
        let json = #"{"reminders":[{"id":"r","agent_id":"a","title":"reddit-sprint","note":"Post the sprint","next_run_at":"2026-11-23T09:20:00.000Z","recurrence":{"kind":"daily","at_local":["09:20","13:10","19:40"],"days":null,"every_minutes":null,"max_runs":null,"month_days":null},"runs":4,"job_id":null,"last_run_at":"2026-11-22T19:40:00.000Z","last_job_id":null,"active":true,"created_at":"2026-11-01T00:00:00.000Z"},{"id":"o","agent_id":"a","title":null,"note":"Check the form\nthen tell the owner","next_run_at":"2026-11-23T08:00:00.000Z","recurrence":null,"runs":0,"job_id":"j","last_run_at":null,"last_job_id":null,"active":true,"created_at":"2026-11-01T00:00:00.000Z"},{"id":"e","agent_id":"a","title":"ended","note":"n","next_run_at":"2026-11-20T08:00:00.000Z","recurrence":{"kind":"interval","at_local":null,"days":null,"every_minutes":20,"max_runs":3},"runs":3,"job_id":null,"last_run_at":null,"last_job_id":null,"active":false,"created_at":"2026-11-01T00:00:00.000Z"}]}"#
        let reminders = try ServiceJSON.decoder.decode(Reminders.self, from: Data(json.utf8)).reminders
        #expect(ReminderFormat.listed(reminders).map(\.id) == ["o", "r"])
        #expect(ReminderFormat.cadence(reminders[0]) == "Daily 9:20 AM, 1:10 PM, 7:40 PM" && ReminderFormat.cadence(reminders[1]) == "Once")
        #expect(ReminderFormat.cadence(reminders[2]) == "Every 20 min, 3 times" && ReminderFormat.name(reminders[1]) == "Check the form")
        #expect(ReminderFormat.spoken(reminders[0]) == "repeats daily at 9:20 AM, 1:10 PM, 7:40 PM")
    }

    /// The day a cadence ends is a day somewhere: the zone is named here, so the words do not depend on the machine's.
    @Test func wordsWhenACadenceEnds() throws {
        func reminder(_ recurrence: String) throws -> Reminder {
            let json = #"{"id":"r","agent_id":"a","title":null,"note":"n","next_run_at":"2026-12-02T14:20:00.000Z","recurrence":\#(recurrence),"runs":0,"last_run_at":null,"active":true,"created_at":"2026-12-01T00:00:00.000Z"}"#
            return try ServiceJSON.decoder.decode(Reminder.self, from: Data(json.utf8))
        }
        let now = try #require(Date.hathInstant("2026-12-01T12:00:00.000Z"))
        let zone = try #require(TimeZone(identifier: "America/New_York")), east = try #require(TimeZone(identifier: "Asia/Seoul"))
        let daily = try reminder(#"{"kind":"daily","at_local":["09:20"],"days":null,"every_minutes":null,"max_runs":null,"until":"2026-12-20T17:00:00.000Z"}"#)
        #expect(ReminderFormat.cadence(daily, now: now, zone: zone) == "Daily 9:20 AM, until Dec 20")
        #expect(ReminderFormat.spoken(daily, now: now, zone: zone) == "repeats daily at 9:20 AM until December 20")
        // 17:00 UTC on the 20th is already the 21st in Seoul.
        #expect(ReminderFormat.cadence(daily, now: now, zone: east) == "Daily 9:20 AM, until Dec 21")
        let counted = try reminder(#"{"kind":"interval","at_local":null,"days":null,"every_minutes":20,"max_runs":3,"until":"2026-12-20T17:00:00.000Z"}"#)
        #expect(ReminderFormat.cadence(counted, now: now, zone: zone) == "Every 20 min, 3 times, until Dec 20")
        let nextYear = try reminder(#"{"kind":"weekly","at_local":["08:00"],"days":["mon"],"every_minutes":null,"max_runs":null,"until":"2027-01-15T17:00:00.000Z"}"#)
        #expect(ReminderFormat.cadence(nextYear, now: now, zone: zone) == "Mon 8:00 AM, until Jan 15, 2027")
        let open = try reminder(#"{"kind":"interval","at_local":null,"days":null,"every_minutes":20,"max_runs":3,"until":null}"#)
        #expect(open.recurrence?.until == nil && ReminderFormat.cadence(open, now: now, zone: zone) == "Every 20 min, 3 times")
        #expect(ReminderFormat.spoken(open, now: now, zone: zone) == "repeats every 20 min")
    }

    @MainActor @Test func hidesTheRemindersCardWhenNothingIsListed() {
        #expect(ReminderSection.shown(.loading) && ReminderSection.shown(.failed("x")))
        #expect(!ReminderSection.shown(.ready([])))
        let reminder = Reminder(id: "m", agentId: "a", title: nil, note: "n", nextRunAt: .now, recurrence: nil)
        #expect(ReminderSection.shown(.ready([reminder])))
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

    @Test func keepsReminderFiringsOutOfTheThread() async throws {
        let lines = AsyncStream<String> { continuation in
            continuation.yield(#"data: {"type":"message","agent_id":"a","from_agent_id":"a","to_agent_id":"a","content":"x","seq":3,"kind":"reminder","at":"2026-11-16T16:00:00.000Z"}"#)
            continuation.yield(#"data: {"type":"schedules_changed","at":"2026-11-16T16:00:00.000Z"}"#)
            continuation.finish()
        }
        var got: [HathEvent] = []
        for try await event in HathClient.events(from: lines) { got.append(event) }
        guard case .message(_, let message) = got[0] else { Issue.record("not a message"); return }
        #expect(message.kind == .reminder && !message.conversational)
        #expect([message].shown.isEmpty)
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
                client?.urlProtocol(self, didLoad: Data(#"{"stopped_tasks":["task/browser/1"],"halt_failed":[{"task":"task/browser/2","error":"nas"}]}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Catcher.self]
        let hath = HathClient(session: URLSession(configuration: configuration))
        try await hath.cancelReminder("m1")
        let result = try await hath.stop(agentId: "a")
        #expect(Catcher.seen == ["DELETE /reminders/m1", "POST /agents/a/stop"])
        #expect(result.stoppedTasks == ["task/browser/1"] && result.haltFailed.first?.task == "task/browser/2")
    }
}
