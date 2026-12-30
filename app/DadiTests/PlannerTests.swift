import Foundation
import Testing
import UIKit
@testable import Khisso

/// Builds plans and tasks on 2026-11-15 in Detroit, so every suite reads the same day.
enum Day {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Detroit")!
        c.locale = Locale(identifier: "en_US")
        return c
    }()

    static func at(_ time: String, _ date: String = "2026-11-15") -> Date {
        try! Date("\(date)T\(time):00-05:00", strategy: .iso8601)
    }

    static var noon: Date { at("12:00") }

    /// Local midnight of `date` (YYYY-MM-DD) in Detroit, right on either side of the November fall back.
    static func midnight(_ date: String) -> Date {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
    }

    static func plan(_ id: String, _ start: String, _ end: String?, rsvp: Rsvp? = nil, allDay: Bool = false, hub: Hub? = nil, owner: String = "schedule-specialist", attended: Bool? = nil, date: String = "2026-11-15", title: String? = nil) -> Plan {
        Plan(id: id, title: title ?? id, body: nil, rsvp: rsvp, startAt: at(start, date), endAt: end.map { at($0, date) }, allDay: allDay, timeZone: nil, attended: attended, place: nil, hub: hub, owner: owner, notes: [])
    }

    static func task(_ id: String, title: String? = nil, opens: String? = "2026-11-10", closes: Date? = nil, done: Bool = false, pastDue: Bool = false, verified: Date? = nil, owner: String = "efficiency-specialist") -> PlanTask {
        PlanTask(id: id, title: title ?? id, body: nil, opensOn: opens, closesAt: closes, done: done, verifiedAt: verified, createdAt: at("08:00", "2026-11-01"), updatedAt: at("08:00", "2026-11-01"), pastDue: pastDue, hub: nil, owner: owner)
    }
}

/// The Day grid lays plans out as thaali does: lanes for overlaps, free time between plans that are not declined.
struct PlannerLayoutTests {
    private let calendar = Day.calendar

    @Test func overlapsGetSideBySideLanes() {
        let segments = PlannerLayout.segments([Day.plan("a", "09:00", "10:00"), Day.plan("b", "09:30", "10:30"), Day.plan("c", "11:00", "12:00")], on: Day.noon, calendar: calendar)
        #expect(segments.map(\.block.id) == ["a", "b", "c"])
        #expect(segments.map(\.lane) == [0, 1, 0])
        #expect(segments.map(\.lanes) == [2, 2, 1])
        #expect(segments[0].startMin == 540)
    }

    @Test func countsWallClockMinutesOnTheFallBackSunday() throws {
        let sunday = Day.at("12:00", "2026-11-01")
        let plan = Plan(id: "p", title: "p", body: nil, rsvp: nil, startAt: try Date("2026-11-01T07:30:00-05:00", strategy: .iso8601), endAt: try Date("2026-11-01T08:30:00-05:00", strategy: .iso8601), allDay: false, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        let segment = try #require(PlannerLayout.segments([plan], on: sunday, calendar: calendar).first)
        #expect(segment.startMin == 450)
        #expect(segment.endMin == 510)
    }

    @Test func aShortPlanIsDrawnForItsMinimumHeight() {
        let segments = PlannerLayout.segments([Day.plan("a", "09:00", "09:20"), Day.plan("b", "09:25", "10:00")], on: Day.noon, calendar: calendar)
        #expect(segments[0].drawnEndMin == 540 + PlannerLayout.minimumSpan)
        #expect(segments.map(\.lane) == [0, 1])
    }

    @Test func aPlanInAnotherZoneShowsItsOwnClockOnlyWhenTheOffsetDiffers() throws {
        let detroit = try #require(TimeZone(identifier: "America/Detroit"))
        let local = Plan(id: "p", title: "p", body: nil, rsvp: nil, startAt: Day.at("09:00"), endAt: Day.at("10:00"), allDay: false, timeZone: "America/New_York", attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        #expect(PlanZone.plannedClock(local, device: detroit) == nil)
        let abroad = Plan(id: "p", title: "p", body: nil, rsvp: nil, startAt: Day.at("09:00"), endAt: Day.at("10:00"), allDay: false, timeZone: "America/Los_Angeles", attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        let words = try #require(PlanZone.plannedClock(abroad, device: detroit))
        #expect(words.hasPrefix("In Los Angeles: ") && words.hasSuffix("PST"))
    }
}

/// Which plans each view draws, from the one filter.
struct PlanFilterTests {
    private let calendar = Day.calendar
    private let trip = Plan(id: "trip", title: "Career fair", body: nil, rsvp: nil, startAt: Day.at("00:00", "2026-11-21"), endAt: Day.at("23:59", "2026-11-22"), allDay: true, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])

    @Test func oneAgentKeepsAPlanOnlyWhileItIsActive() {
        #expect(PlanOwner.agent("health-specialist", active: { _ in true }) == "health-specialist")
        #expect(PlanOwner.agent("health-specialist", active: { _ in false }) == nil)
        #expect(PlanOwner.agent("manual", active: { _ in true }) == nil)
        #expect(PlanOwner.agent("ingest", active: { _ in true }) == nil)
        #expect(PlanOwner.keptBy("ingest") == nil && PlanOwner.keptBy("cs-102-specialist") == "cs-102-specialist")
    }

    @Test func theMonthGridRunsWholeWeeksFromMonday() {
        let grid = PlannerLayout.monthGrid(Day.noon, calendar: calendar)
        #expect(grid.count % 7 == 0)
        #expect(calendar.component(.weekday, from: grid[0]) == 2)
    }
}

/// A formatted clock with its narrow no-break spaces read as plain ones, so a test compares words.
private func plain(_ text: String) -> String {
    text.replacingOccurrences(of: "\u{202f}", with: " ").replacingOccurrences(of: "\u{a0}", with: " ")
}

/// The words the Planner uses: durations exact under three hours, whole hours after, then days.
struct PhraseTests {
    private let calendar = Day.calendar

    @Test func durationsAreExactUnderThreeHours() {
        #expect(Phrase.duration(25 * 60) == "25 min")
        #expect(Phrase.duration(90 * 60) == "1 h 30 min")
        #expect(Phrase.duration(20) == "under a minute" && Phrase.duration(30 * 60) == "30 min")
        #expect(Phrase.duration(3 * 24 * 3600) == "3 days")
    }

    @Test func relativeAgesAreCompactAndRoundToWholeHoursFromThreeHours() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(RelativeAge.span(179 * 60) == "2h 59m")
        #expect(RelativeAge.span(8 * 3600 + 7 * 60) == "8h")
        #expect(RelativeAge.span(59 * 86_400) == "8w" && RelativeAge.span(9 * 86_400) == "9d" && RelativeAge.span(90 * 86_400) == "3mo")
        #expect(RelativeAge.text(now.addingTimeInterval(17 * 60), now: now) == "in 17m")
        #expect(RelativeAge.text(now.addingTimeInterval(2), now: now) == "now")
        #expect(RelativeAge.text(now.addingTimeInterval(-2 * 86_400), now: now) == "2d ago")
        #expect(RelativeAge.spoken("Last active 5h ago · 1 tool call · ran 1h 5m") == "Last active 5 hours ago · 1 tool call · ran 1 hour 5 minutes")
    }

    @Test func daysAreNamedRelativeToNow() {
        let now = Day.noon
        #expect(Phrase.dayWord(Day.at("09:00", "2026-11-16"), now: now, calendar: calendar) == "tomorrow")
        #expect(Phrase.dayWord(Day.at("09:00", "2026-11-14"), now: now, calendar: calendar) == "yesterday")
        #expect(Phrase.dayWord(Day.at("09:00", "2026-11-20"), now: now, calendar: calendar) == "Fri")
        #expect(Phrase.dayWord(Day.at("09:00", "2026-11-28"), now: now, calendar: calendar) == "Nov 28")
        #expect(plain(Phrase.moment(Day.at("23:59", "2026-11-20"), now: now, calendar: calendar)) == "Fri 11:59 PM")
    }

    @Test func lastConfirmedNamesHowLongAgo() {
        #expect(Phrase.confirmed(Day.at("12:00", "2026-11-12"), now: Day.noon) == "Last confirmed 3d ago")
        #expect(Phrase.confirmed(nil, now: Day.noon) == nil)
    }
}

/// Where a plan or task stands in time, and what it says about itself.
struct TimeStateTests {
    private let calendar = Day.calendar

    @Test func aDeclinedPlanIsNeverNowOrNext() {
        let declined = Day.plan("d", "11:30", "12:30", rsvp: .no)
        #expect(PlanTime.state(declined, now: Day.noon, nextID: nil) == .later)
        #expect(DayStanding([Day.plan("d", "14:00", "15:00", rsvp: .no)], now: Day.noon).next == nil)
        #expect(PlanTime.state(Day.plan("d", "09:00", "10:00", rsvp: .no), now: Day.noon, nextID: nil) == .past)
    }

    @Test func statusReadsAsALabelledPhrase() {
        func status(_ plan: Plan) -> String {
            plain(PlanTime.status(plan, now: Day.noon, state: PlanTime.state(plan, now: Day.noon, nextID: plan.id), calendar: calendar))
        }
        #expect(status(Day.plan("a", "11:30", "12:42")) == "Now · 42 min left")
        #expect(status(Day.plan("b", "12:25", "13:00")) == "Starts in 25m")
        #expect(status(Day.plan("c", "09:00", "10:00")) == "Ended 2h ago")
        #expect(status(Day.plan("d", "09:00", "10:00", date: "2026-11-14")) == "Ended yesterday")
        #expect(status(Day.plan("e", "09:00", "10:00", date: "2026-11-16")) == "Starts tomorrow 9:00 AM")
        #expect(status(Day.plan("f", "00:00", "23:59", allDay: true)) == "All day")
    }

    @Test func aPlanThatEndedAddsWhatTheOwnerSaid() {
        let plan = Day.plan("a", "03:00", "04:00", attended: true)
        #expect(PlanTime.situation(plan, now: Day.noon, state: .past, calendar: calendar) == "Ended 8h ago · Attended")
    }

    @Test func aTaskSaysWhereItStands() {
        func status(_ task: PlanTask) -> TaskStatus {
            let found = PlanTime.taskStatus(task, now: Day.noon, calendar: calendar)
            return TaskStatus(label: plain(found.label), tone: found.tone)
        }
        #expect(status(Day.task("a", closes: Day.at("12:17"))) == TaskStatus(label: "Closes today 12:17 PM · in 17m", tone: .soon))
        #expect(status(Day.task("b", closes: Day.at("23:59", "2026-11-20"))) == TaskStatus(label: "Closes Fri 11:59 PM · in 5d", tone: .open))
        #expect(status(Day.task("c", closes: Day.at("23:59", "2026-11-10"))) == TaskStatus(label: "Past due by 4d", tone: .late))
        #expect(status(Day.task("d")) == TaskStatus(label: "No close date", tone: .none))
        #expect(status(Day.task("e", done: true)) == TaskStatus(label: "Done", tone: .done))
    }
}

/// A day's checklist: its groups, sorting, one meta line, course label and Someday groups.
struct TaskLogicTests {
    private let calendar = Day.calendar

    @Test func tasksGroupIntoPastDueOpenAndDone() {
        let tasks = [
            Day.task("late", closes: Day.at("23:59", "2026-11-13"), pastDue: true),
            Day.task("soon", closes: Day.at("17:00")),
            Day.task("later", closes: Day.at("23:59", "2026-11-17")),
            Day.task("done", closes: Day.at("09:00"), done: true),
            Day.task("future", opens: "2026-11-20", closes: Day.at("23:59", "2026-11-22")),
            Day.task("someday", opens: nil),
        ]
        let groups = TaskLogic.groups(tasks, on: Day.noon, calendar: calendar)
        #expect(groups.pastDue.map(\.id) == ["late"])
        #expect(groups.open.map(\.id) == ["soon", "later"])
        #expect(groups.done.map(\.id) == ["done"])
        #expect(TaskLogic.progress(groups) == (1, 4))
    }

    @Test func theMetaLineCombinesStatusAndCourseUnlessTheTitleNamesIt() {
        let hub = Hub(id: "h", title: "BIO 150 class")
        func task(_ title: String, hub: Hub?) -> PlanTask {
            PlanTask(id: "t", title: title, body: nil, opensOn: "2026-11-01", closesAt: Day.at("23:59", "2026-11-03"), done: false, verifiedAt: nil, createdAt: Day.noon, updatedAt: Day.noon, pastDue: true, hub: hub, owner: "manual")
        }
        #expect(TaskLogic.meta(task("Codon survey due", hub: hub), now: Day.noon, calendar: calendar) == "Past due by 11d · BIO 150 class")
        #expect(TaskLogic.meta(task("BIO 150 — Codon survey", hub: hub), now: Day.noon, calendar: calendar) == "Past due by 11d")
        #expect(TaskLogic.meta(task("Read BIO 150 class notes", hub: hub), now: Day.noon, calendar: calendar) == "Past due by 11d")
        #expect(TaskLogic.meta(task("Pay rent", hub: nil), now: Day.noon, calendar: calendar) == "Past due by 11d")
    }

    @Test func repeatedTitlesGroupUnderOneLabelWithoutTheirNumber() {
        let groups = TaskLogic.groupByTitle([Day.task("a", title: "Gym training split 1"), Day.task("b", title: "Gym training split 12"), Day.task("c", title: "Organize the garage")])
        #expect(groups.map(\.label) == ["Gym training split", "Organize the garage"])
        #expect(groups[0].items.count == 2 && groups[1].items.count == 1)
    }

    @Test func aSomedayTaskShowsCheckedAgoOnlyFromADayOn() {
        #expect(TaskLogic.checkedAgo(Day.task("a", verified: Day.at("12:00", "2026-11-12")), now: Day.noon) == "Checked 3d ago")
        #expect(TaskLogic.checkedAgo(Day.task("a", verified: Day.at("06:00")), now: Day.noon) == nil)
        #expect(TaskLogic.checkedAgo(Day.task("a"), now: Day.noon) == nil)
    }
}


/// A tick shows at once, is put back with its reason when it is not saved, and reports the failure.
@MainActor
struct TaskTickerTests {
    private enum Refused: LocalizedError {
        case offline
        var errorDescription: String? { "dadi is offline" }
    }

    @Test func aTickShowsAtOnceAndSavesWhatWasAsked() async {
        let saved = Saved()
        let ticker = TaskTicker { id, done in await saved.add("\(id):\(done)") }
        let task = Day.task("t1")
        let write = ticker.tick(id: task.id, title: task.title, done: true)
        #expect(ticker.isDone(task))
        #expect(ticker.shown([task])[0].done)
        await write.value
        #expect(await saved.items == ["t1:true"])
        #expect(ticker.marks["t1"]?.confirmed == true && ticker.failure == nil)
    }

    @Test func aTickThatFailsIsPutBackWithTheReason() async {
        let ticker = TaskTicker { _, _ in throw Refused.offline }
        let task = Day.task("t1")
        await ticker.tick(id: task.id, title: task.title, done: true).value
        #expect(!ticker.isDone(task))
        #expect(ticker.marks["t1"] == nil)
        #expect(ticker.failure?.message == "dadi is offline" && ticker.failure?.title == "t1")
    }

    @Test func aRowStaysInItsGroupUntilItHasLeft() async throws {
        let ticker = TaskTicker { _, _ in }
        let task = Day.task("t1", closes: Day.at("17:00"))
        await ticker.tick(id: task.id, title: task.title, done: true).value
        #expect(ticker.placed([task])[0].done == false)
        #expect(ticker.shown([task])[0].done)
        try await Task.sleep(for: .milliseconds(700))
        #expect(ticker.placed([task])[0].done)
        ticker.settle()
        #expect(ticker.marks.isEmpty)
    }

    @Test func aTickYaadHasNotSavedSurvivesAReload() async {
        let ticker = TaskTicker { _, _ in try await Task.sleep(for: .seconds(5)) }
        ticker.tick(id: "t1", title: "Pay rent", done: true)
        ticker.settle()
        #expect(ticker.marks["t1"] != nil)
    }
}

private actor Saved {
    private(set) var items: [String] = []
    func add(_ item: String) { items.append(item) }
}


/// Answers every request with a status and records its method and path, so a test sees which routes the client calls.
final class Recording: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var seen: [(method: String, path: String, body: String)] = []
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var reply = "{}"

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 2048)
            while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; body.append(buffer, count: n) }
            stream.close()
        }
        Self.seen.append((request.httpMethod ?? "", request.url?.path ?? "", String(decoding: request.httpBody ?? body, as: UTF8.self)))
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.reply.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    static func session(status: Int = 200, reply: String = "{}") -> URLSession {
        seen = []
        self.status = status
        self.reply = reply
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Recording.self]
        return URLSession(configuration: config)
    }
}

/// Every suite that records requests runs one at a time, since they share one recorder.
@Suite(.serialized) enum Recorded {}

extension Recorded {
/// Yaad's planner routes: the paths and bodies the client sends, and what it decodes.
struct YaadRoutesTests {
    private let plan = #"{"id":"p1","title":"Study","body":null,"rsvp":"no","start_at":"2026-11-15T14:00:00.000Z","end_at":null,"all_day":false,"time_zone":null,"attended":null,"place":{"id":"x","title":"Wells","address":null,"room":"B1"},"hub":null,"owner":"manual","notes":[]}"#

    @Test func plansPostToThePlannerRouteWithNoView() async throws {
        let yaad = YaadClient(session: Recording.session(reply: #"{"items":[\#(plan)]}"#))
        let plans = try await yaad.plans(from: Day.at("00:00"), to: Day.at("23:59"))
        #expect(Recording.seen.map(\.path) == ["/planner/plans"] && Recording.seen[0].method == "POST")
        #expect(Recording.seen[0].body.contains("\"from\"") && Recording.seen[0].body.contains("\"to\"") && !Recording.seen[0].body.contains("view"))
        #expect(plans.count == 1 && plans[0].declined && plans[0].endAt == nil && plans[0].place?.room == "B1")
    }

    @Test func tasksPostADayOrSomeday() async throws {
        let yaad = YaadClient(session: Recording.session(reply: #"{"items":[]}"#))
        _ = try await yaad.tasks(on: "2026-11-15")
        _ = try await yaad.somedayTasks()
        #expect(Recording.seen.allSatisfy { $0.path == "/planner/tasks" && $0.method == "POST" })
        #expect(Recording.seen.count == 3 && Recording.seen[0].body.contains("2026-11-15"))
        #expect(Recording.seen.dropFirst().contains { $0.body.contains("\"someday\":true") })
    }

    @Test func ticksAndAttendanceUseTheNewWriteRoutes() async throws {
        let yaad = YaadClient(session: Recording.session(reply: #"{"task_id":"t","done":true,"plan_id":"p","attended":null}"#))
        _ = try await yaad.setDone(true, task: "t")
        _ = try await yaad.setAttended(nil, plan: "p")
        #expect(Recording.seen.map(\.path) == ["/planner/tasks/done", "/planner/plans/attended"])
        #expect(Recording.seen.allSatisfy { $0.method == "PUT" })
        #expect(Recording.seen[1].body.contains("\"attended\":null"))
    }

    @Test func aRefusedWriteSurfacesTheServicesError() async {
        let yaad = YaadClient(session: Recording.session(status: 404, reply: #"{"error":{"type":"not_found","message":"No such plan"}}"#))
        await #expect(throws: ServiceError.self) { _ = try await yaad.setAttended(true, plan: "nope") }
    }
}
}

extension Recorded {
/// Going and attendance each show at once, are saved to Yaad directly, and are put back when they are not saved.
@MainActor struct PlannerActionsTests {
    private let undo: UndoLedger

    init() {
        let manager = UndoManager()
        undo = UndoLedger(manager: { manager })
    }

    private func actions(status: Int = 200, message: @escaping (String, String?) -> Void = { _, _ in }) -> PlannerActions {
        PlannerActions(store: PlannerStore(yaad: YaadClient(session: Recording.session(status: status, reply: status == 200 ? #"{"plan_id":"a","attended":true}"# : #"{"error":{"type":"boom","message":"boom"}}"#))), undo: undo, message: message, reachable: { $0 == "schedule-specialist" }, nameOf: { $0 })
    }

    @Test func anAttendanceAnswerShowsAtOnceAndIsSaved() async throws {
        let actions = actions()
        let plan = Day.plan("a", "09:00", "10:00")
        actions.setAttended(true, on: plan)
        #expect(actions.shown(plan).attended == true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(Recording.seen.map(\.path) == ["/planner/plans/attended"] && actions.answerFailure == nil)
    }

    @Test func anAttendanceAnswerThatFailsIsPutBack() async throws {
        let actions = actions(status: 500)
        let plan = Day.plan("a", "09:00", "10:00", attended: false)
        actions.setAttended(true, on: plan)
        #expect(actions.shown(plan).attended == true)
        try await Task.sleep(for: .milliseconds(400))
        #expect(actions.shown(plan).attended == false)
        #expect(actions.answerFailure?.contains("boom") == true)
    }

    @Test func goingShowsAtOnceIsSavedDirectlyAndAsksNoAgent() async throws {
        var opened = false
        let actions = actions { _, _ in opened = true }
        let plan = Day.plan("a", "14:00", "15:00", attended: false)
        actions.setGoing(.no, on: plan)
        #expect(actions.shown(plan).rsvp == .no && actions.shown(plan).attended == false)
        try await Task.sleep(for: .milliseconds(300))
        #expect(Recording.seen.map(\.path) == ["/planner/plans/rsvp"] && Recording.seen.first?.body.contains(#""rsvp":"no""#) == true)
        #expect(!opened && actions.answerFailure == nil)
    }

    @Test func clearingGoingSendsNull() async throws {
        let actions = actions()
        actions.setGoing(nil, on: Day.plan("a", "14:00", "15:00", rsvp: .yes))
        try await Task.sleep(for: .milliseconds(300))
        #expect(Recording.seen.first?.body.contains(#""rsvp":null"#) == true)
    }

    @Test func aGoingAnswerYaadRefusesIsPutBackWithTheReason() async throws {
        let actions = actions(status: 409)
        let plan = Day.plan("a", "09:00", "10:00", rsvp: .yes)
        actions.setGoing(.no, on: plan)
        #expect(actions.shown(plan).rsvp == .no)
        try await Task.sleep(for: .milliseconds(400))
        #expect(actions.shown(plan).rsvp == .yes && actions.answerFailure?.contains("boom") == true)
    }

    @Test func oneAnswerNeverMovesTheOtherAndAReloadSettlesEach() async throws {
        let actions = actions()
        let plan = Day.plan("a", "09:00", "10:00")
        actions.setGoing(.yes, on: plan)
        actions.setAttended(false, on: plan)
        #expect(actions.shown(plan).rsvp == .yes && actions.shown(plan).attended == false)
        actions.settle([plan.answered(rsvp: .yes)])
        #expect(actions.shown(plan).rsvp == nil && actions.shown(plan).attended == false)
        try await Task.sleep(for: .milliseconds(300))
    }

    @Test func aShakeTakesAGoingAnswerBack() async throws {
        let actions = actions()
        let plan = Day.plan("a", "14:00", "15:00")
        actions.setGoing(.yes, on: plan)
        undo.revert("going-a", as: "Clear Answer")
        #expect(actions.shown(plan).rsvp == nil)
        try await Task.sleep(for: .milliseconds(300))
        #expect(Recording.seen.map(\.path) == ["/planner/plans/rsvp", "/planner/plans/rsvp"])
    }

    @Test func nobodyIsMessagedForASourceOrARetiredAgent() {
        var opened = false
        let actions = actions { _, _ in opened = true }
        actions.messageOwner("manual")
        actions.messageOwner("retired-specialist")
        #expect(!opened && actions.agent(for: "manual") == nil && actions.agent(for: "retired-specialist") == nil)
    }
}
}


extension Recorded {
/// A task with no close is Someday wherever tasks are counted, even when it has an opening.
struct SomedayTaskTests {
    private let calendar = Day.calendar

    @Test func aTaskWithOnlyAnOpeningIsSomedayAndLeavesTheChecklistAndItsCount() {
        let opening = Day.task("open-only", opens: "2026-11-10", closes: nil)
        let dated = Day.task("dated", closes: Day.at("17:00"))
        #expect(TaskLogic.isSomeday(opening) && !TaskLogic.isSomeday(dated))
        let groups = TaskLogic.groups([opening, dated], on: Day.noon, calendar: calendar)
        #expect(groups.open.map(\.id) == ["dated"] && TaskLogic.progress(groups) == (0, 1))
        #expect(PlannerDay(day: Day.noon, plans: [], tasks: [opening, dated], now: Day.noon, calendar: calendar).left == 1)
    }

    @Test func theSomedayListHoldsEachOpenSomedayTaskOnce() {
        let a = Day.task("a", title: "Banana", opens: nil)
        let b = Day.task("b", title: "Apple", opens: "2026-11-10")
        let done = Day.task("c", opens: nil, done: true)
        let dated = Day.task("d", closes: Day.at("17:00"))
        #expect(TaskLogic.someday([a, b, a, done, dated]).map(\.id) == ["b", "a"])
    }

    @Test func theSomedayRequestJoinsTheWindowlessListWithTodaysUndatedTasks() async throws {
        let json = #"{"items":[{"id":"w","title":"W","body":null,"opens_on":null,"closes_at":null,"done":false,"verified_at":null,"created_at":"2026-11-01T08:00:00.000Z","updated_at":"2026-11-01T08:00:00.000Z","past_due":false,"hub":null,"owner":"manual"}]}"#
        let yaad = YaadClient(session: Recording.session(reply: json))
        let tasks = try await yaad.somedayTasks()
        #expect(tasks.map(\.id) == ["w"])
        #expect(Recording.seen.count == 2 && Recording.seen.allSatisfy { $0.path == "/planner/tasks" })
    }
}
}

/// Video-call links: found in a plan's place, body or notes, named by service, and never taken for an address.
struct MeetingLinkTests {
    private func plan(address: String? = nil, title: String = "Call", body: String? = nil, notes: [PlanNote] = []) -> Plan {
        Plan(id: "p", title: "Advising", body: body, rsvp: nil, startAt: Day.at("10:00"), endAt: Day.at("11:00"), allDay: false, timeZone: nil, attended: nil, place: PlanPlace(id: "x", title: title, address: address, room: nil), hub: nil, owner: "manual", notes: notes)
    }

    @Test func namesTheServiceAndHost() {
        let zoom = meetingLink(plan(address: "https://us02web.zoom.us/j/123?pwd=a"))
        #expect(zoom?.service == "Zoom" && zoom?.host == "us02web.zoom.us")
        #expect(meetingLink(plan(body: "Join at https://meet.google.com/abc-defg-hij please"))?.service == "Google Meet")
        #expect(meetingLink(plan(notes: [PlanNote(id: "n", title: "Link", body: "https://teams.microsoft.com/l/meetup-join/x")]))?.service == "Microsoft Teams")
        #expect(meetingLink(plan(title: "https://acme.webex.com/meet/jo"))?.service == "Video call")
        #expect(meetingLink(plan(body: "https://facetime.apple.com/join#v=1"))?.service == "Video call")
    }

    @Test func aPlanWithoutACallLinkHasNone() {
        #expect(meetingLink(plan(address: "100 Example Rd, Sampletown", body: "See https://example.com/syllabus")) == nil)
        #expect(meetingLink(plan(title: "Sample Hall")) == nil)
    }

    @Test func aLinkIsNeverAStreetAddress() {
        #expect(plan(address: "https://zoom.us/j/1").street == nil)
        #expect(plan(address: "100 Example Rd").street == "100 Example Rd")
        #expect(Directions.url(to: plan(address: "https://zoom.us/j/1").place) == nil)
        #expect(Directions.url(to: plan(address: "100 Example Rd").place) != nil)
    }
}



/// How a plan card looks: the owner's two answers decide it, and attendance wins.
struct PlanCardLookTests {
    @Test func theCardStateFollowsAttendanceThenGoing() {
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00")) == .open)
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00", rsvp: .yes)) == .going)
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00", rsvp: .no)) == .declined)
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00", attended: true)) == .attended)
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00", rsvp: .no, attended: true)) == .attended)
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00", attended: false)) == .missed)
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00", rsvp: .yes, attended: false)) == .missed)
        #expect(PlanCardState.of(Day.plan("p", "09:00", "10:00", rsvp: .no, attended: false)) == .declined)
    }

    @Test func anAttendedCardIsSolidFirmlyBorderedAndCaptioned() {
        let attended = PlanCardLook(.attended)
        #expect(attended.fill == .attended && attended.border == .attended && attended.lineWidth > PlanCardLook(.open).lineWidth)
        #expect(attended.check && attended.caption == "Attended" && attended.opacity == 1 && !attended.hatched)
    }

    @Test func onlyTheUnansweredCardIsRaisedGoingIsQuietAndNotGoingIsHatched() {
        #expect(PlanCardLook(.open).raised && !PlanCardLook(.open).muted && PlanCardLook(.open).opacity == 1)
        let going = PlanCardLook(.going)
        #expect(!going.raised && going.muted && going.opacity < 1 && !going.hatched)
        let declined = PlanCardLook(.declined)
        #expect(declined.hatched && declined.muted && declined.fill == .none)
        let missed = PlanCardLook(.missed)
        #expect(missed.fill == .missed && !missed.hatched && missed.caption == "Didn’t attend")
    }

    @Test func thePlanThatIsOnCarriesTheAccentRimOverItsAnswer() {
        #expect(PlanCardLook(.open, on: true).border == .now && PlanCardLook(.going, on: true).border == .now)
        #expect(PlanCardLook(.attended, on: true) == PlanCardLook(.attended) && PlanCardLook(.declined, on: true) == PlanCardLook(.declined))
    }

    @Test func everyStateLooksDifferent() {
        let looks = [PlanCardState.open, .going, .declined, .attended, .missed].map { PlanCardLook($0) }
        #expect(Set(looks.map { "\($0.fill)|\($0.border)|\($0.hatched)" }).count == looks.count)
    }
}


/// Landscape is allowed on every page of Home; join and connecting stay upright.
struct OrientationPolicyTests {
    @Test func everyHomePageMayTurnAndTheEntryScreensStayPortrait() {
        #expect(OrientationPolicy.mask(for: .home) == .allButUpsideDown)
        #expect(OrientationPolicy.mask(for: .join) == .portrait)
        #expect(OrientationPolicy.mask(for: .connecting) == .portrait)
    }
}



extension Recorded {
/// Asking an agent to give a Someday task a day: the words, the guard, and the one POST /messages it makes.
@MainActor
struct SomedayAskRecordedTests {
    private let friday: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: DateComponents(year: 2026, month: 11, day: 27))!
    }()
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test func oneAskPostsTheExactWordsToTheOwnerAsAMessage() async {
        let hath = HathClient(session: Recording.session(reply: #"{"to_agent_id":"schedule-specialist","content":"x","seq":4,"created_at":"2026-11-27T10:00:00.000Z"}"#))
        let threads = ThreadsStore(hath: hath)
        let asks = SomedayAsks(threads: threads)
        await asks.ask(task: "t1", title: "Plan a weekend trip to Detroit", agentId: "schedule-specialist", agentName: "schedule-specialist", day: friday, calendar: calendar)
        #expect(Recording.seen.count == 1 && Recording.seen[0].method == "POST" && Recording.seen[0].path == "/messages")
        let body = try? JSONSerialization.jsonObject(with: Data(Recording.seen[0].body.utf8)) as? [String: String]
        #expect(body == ["to_agent_id": "schedule-specialist", "content": "Please schedule \"Plan a weekend trip to Detroit\" for Fri, Nov 27."])
        #expect(asks.pending(for: "t1", at: friday)?.text == "Asked schedule-specialist to schedule · Fri, Nov 27")
        await asks.ask(task: "t1", title: "Plan a weekend trip to Detroit", agentId: "schedule-specialist", agentName: "schedule-specialist", day: friday, calendar: calendar)
        #expect(Recording.seen.count == 1)
    }

    @Test func aFailedSendPutsTheTaskBackWithALineSayingWhy() async {
        let hath = HathClient(session: Recording.session(status: 502, reply: #"{"error":{"type":"upstream","message":"Hath is down"}}"#))
        let asks = SomedayAsks(threads: ThreadsStore(hath: hath))
        await asks.ask(task: "t1", title: "Fix the gate", agentId: "a", agentName: "a", day: friday, now: friday, calendar: calendar)
        #expect(asks.pending(for: "t1", at: friday) == nil && asks.failed == 1)
        #expect(asks.problem?.hasPrefix("Couldn't send to a: ") == true)
        await asks.ask(task: "t1", title: "Fix the gate", agentId: "a", agentName: "a", day: friday, now: friday, calendar: calendar)
        #expect(Recording.seen.count == 2)
    }
}
}

/// A Talk to Dadi send that fails puts the words back in the composer with the reason, and sending again clears it.
@MainActor @Suite(.serialized) struct RouterSendFailureTests {
    @Test func aFailedSendKeepsTheDraftAndSaysWhy() async throws {
        let session = Recording.session(status: 502, reply: #"{"error":{"type":"upstream_unreachable","message":"The router could not reach its model."}}"#)
        let dock = RouterDock()
        dock.draft = "Move the rent reminder"
        dock.send(threads: ThreadsStore(hath: HathClient(session: session)), files: FilesStore(nas: NasClient(session: session)), sent: { _ in })
        for _ in 0..<100 where dock.sending { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!dock.sending)
        #expect(dock.draft == "Move the rent reminder")
        #expect(dock.sendError?.isEmpty == false)
    }

    /// A send that fails keeps the words as the outgoing message with the reason and leaves the composer empty; Edit
    /// takes them back; nothing else can be sent while it stands.
    @MainActor @Test func aFailedSendStaysAsTheOutgoingMessageUntilEdited() async throws {
        let session = Recording.session(status: 502, reply: #"{"error":{"type":"upstream_unreachable","message":"Hath is not reachable."}}"#)
        let draft = ThreadDraft()
        draft.text = "Is the quiz on Friday?"
        draft.send(threads: ThreadsStore(hath: HathClient(session: session)), files: FilesStore(nas: NasClient(session: session)), to: "cs-101-specialist")
        #expect(draft.text.isEmpty && draft.outgoing?.words == "Is the quiz on Friday?" && draft.outgoing?.failure == nil, "it shows at once")
        for _ in 0..<100 where draft.sending { try await Task.sleep(for: .milliseconds(20)) }
        #expect(draft.outgoing?.failure?.isEmpty == false)
        draft.text = "another"
        #expect(!draft.canSend, "one message at a time")
        draft.text = ""
        draft.edit()
        #expect(draft.text == "Is the quiz on Friday?" && draft.outgoing == nil)
    }

    /// A send Hath accepts stays as the outgoing message until the thread holds a message at or past its seq.
    @MainActor @Test func anAcceptedSendStaysUntilTheThreadHoldsIt() async throws {
        let session = Recording.session(status: 200, reply: #"{"to_agent_id":"cs-101-specialist","content":"Hello","seq":42,"created_at":"2026-12-25T10:00:00Z"}"#)
        let draft = ThreadDraft()
        draft.text = "Hello"
        draft.send(threads: ThreadsStore(hath: HathClient(session: session)), files: FilesStore(nas: NasClient(session: session)), to: "cs-101-specialist")
        for _ in 0..<100 where draft.sending { try await Task.sleep(for: .milliseconds(20)) }
        #expect(draft.outgoing?.seq == 42 && draft.delivered?.seq == 42)
        draft.settle(held: 41)
        #expect(draft.outgoing != nil)
        draft.settle(held: 42)
        #expect(draft.outgoing == nil)
    }
}
