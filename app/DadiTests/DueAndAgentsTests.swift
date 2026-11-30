import Foundation
import Testing
@testable import Khisso

/// Agents lists conversations by day, with a dot while an agent runs.
@Suite struct AgentGroupsTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Detroit")!
        c.locale = Locale(identifier: "en_US")
        return c
    }()

    private let now = try! Date("2026-11-09T15:00:00-05:00", strategy: .iso8601)

    private func thread(_ id: String, at: String, unread: Int = 0) throws -> ThreadSummary {
        let body = #"{"agent_id":"\#(id)","agent_name":"\#(id)","last_message":"hi","last_at":"\#(at)","from_user":false,"unread":\#(unread),"read_seq":null}"#
        return try ServiceJSON.decoder.decode(ThreadSummary.self, from: Data(body.utf8))
    }

    @Test func headsDaysAsTodayYesterdayThenTheDate() throws {
        func label(_ iso: String) throws -> String { AgentGroups.dayLabel(try Date(iso, strategy: .iso8601), now: now, calendar: calendar) }
        #expect(try label("2026-11-09T01:00:00-05:00") == "Today")
        #expect(try label("2026-11-08T23:59:00-05:00") == "Yesterday")
        #expect(try label("2026-11-05T12:00:00-05:00") == "Thu, Nov 5")
    }

    private func entry(_ id: String, _ state: AgentState = .idle, standing: Standing.Kind? = nil, thread: ThreadSummary? = nil) -> AgentEntry {
        let open = standing.map { Standing(kind: $0, seq: 1, content: "?", at: now) }
        return AgentEntry(id: id, name: id, icon: "clock", presence: Presence(state: state, activity: nil, waitingOn: [], standing: open, since: nil), thought: nil, overdue: false, thread: thread)
    }

    @Test func nowHoldsWhoWorksWaitsHasUnreadOrStandsOpenInThatOrder() throws {
        let entries = [
            entry("idle-old", thread: try thread("idle-old", at: "2026-11-02T10:00:00-05:00")),
            entry("unread", thread: try thread("unread", at: "2026-11-09T09:00:00-05:00", unread: 1)),
            entry("waiting", .waiting), entry("working-b", .working), entry("working-a", .working),
            entry("asks", standing: .needsInput), entry("stopped", .stopped),
            entry("idle-new", thread: try thread("idle-new", at: "2026-11-09T14:00:00-05:00")), entry("idle-none"),
        ]
        let split = AgentGroups.split(entries, filter: .all, matching: "")
        #expect(split.now.map(\.id) == ["asks", "working-a", "working-b", "waiting", "unread"])
        #expect(split.rest.map(\.id) == ["idle-new", "idle-old", "idle-none", "stopped"])
    }

    @Test func theSearchAndTheFilterNarrowBothHalves() throws {
        let entries = [entry("alpha", .working), entry("alpine"), entry("beta", .working), entry("gamma", .stopped)]
        #expect(AgentGroups.split(entries, filter: .all, matching: " ALP ").now.map(\.id) == ["alpha"])
        #expect(AgentGroups.split(entries, filter: .all, matching: " ALP ").rest.map(\.id) == ["alpine"])
        #expect(AgentGroups.split(entries, filter: .stopped, matching: "").rest.map(\.id) == ["gamma"])
        #expect(AgentGroups.split(entries, filter: .working, matching: "zzz") == AgentGroups.Split(now: [], rest: []))
    }

    @Test func showsTheTimeTodayThenTheDay() throws {
        #expect(AgentGroups.when(try Date("2026-11-08T20:00:00-05:00", strategy: .iso8601), now: now, calendar: calendar) == "Yesterday")
        #expect(AgentGroups.when(try Date("2026-11-09T14:05:00-05:00", strategy: .iso8601), now: now, calendar: calendar).contains("2:05"))
    }
}

/// The dock's one composer: who it is for and what a thread's draft keeps.
@Suite struct DockComposerTests {
    @Test func theDadiBarShowsOnEveryRootPageIncludingAgents() {
        for page in [HomeView.Page.dadi, .planner, .ghar, .chaavi, .system] {
            #expect(DockPresentation.of(page: page) == .dadi)
        }
    }

    @Test func anOpenThreadPutsItsOwnComposerInTheDockAccessory() {
        #expect(DockPresentation.of(page: .thread("career")) == .thread("career"))
        #expect(DockPresentation.of(page: .thread("health")) != .thread("career"))
    }

    @Test func aDraftSendsWithWordsOrFilesAndNotWhileOneIsGoing() {
        #expect(!ThreadDraft.canSend(text: "  \n", files: 0, sending: false))
        #expect(ThreadDraft.canSend(text: "hi", files: 0, sending: false))
        #expect(ThreadDraft.canSend(text: "", files: 1, sending: false))
        #expect(!ThreadDraft.canSend(text: "hi", files: 0, sending: true))
    }

    @MainActor @Test func eachAgentKeepsItsOwnDraftAcrossVisits() {
        let drafts = ThreadDrafts()
        drafts.draft(for: "career").text = "half a thought"
        #expect(drafts.draft(for: "career").text == "half a thought")
        #expect(drafts.draft(for: "health").text.isEmpty)
    }

    @MainActor @Test func quotingAMessageKeepsItWithThatAgentsDraft() throws {
        let draft = ThreadDraft()
        #expect(draft.quote == nil)
        let json = #"{"seq":4,"from_agent_id":"career","to_agent_id":null,"content":"hello","created_at":"2026-11-09T10:00:00.000Z"}"#
        draft.reply(to: try ServiceJSON.decoder.decode(DurableMessage.self, from: Data(json.utf8)))
        #expect(draft.quote?.seq == 4)
    }
}

/// Someday opens over the Day view, and the thread's status pill stays large.
@Suite struct SomedayAndPillTests {
    @Test func somedayIsNotAViewSoOpeningItLeavesTheViewsAlone() {
        #expect(PlannerMode.allCases == [.day, .month])
        #expect(PlannerMode(rawValue: "Week") == nil)
        #expect(!PlannerMode.allCases.map(\.rawValue).contains("Someday"))
    }

    @Test func theThreadStatusPillIsAModestStepAboveItsOriginal36() {
        #expect((39...42).contains(ActivityPill.height))
    }
}

/// The week strip pages by weeks and keeps the weekday; asleep tasks are inert.
@Suite struct WeekStripAndTaskTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    @Test func pagingToAnotherWeekKeepsTheSelectedWeekday() throws {
        let wednesday = try Date("2026-11-11T15:00:00Z", strategy: .iso8601)
        let nextMonday = try Date("2026-11-16T00:00:00Z", strategy: .iso8601)
        let next = try #require(WeekStrip.day(in: nextMonday, keeping: wednesday, calendar: calendar))
        #expect(next == (try Date("2026-11-18T00:00:00Z", strategy: .iso8601)))
    }

    @Test func theStripReachesWeeksEitherSideOfThisOne() throws {
        let now = try Date("2026-11-11T15:00:00Z", strategy: .iso8601)
        let weeks = WeekStrip.weeks(around: now, calendar: calendar)
        #expect(weeks.count == 2 * WeekStrip.reach + 1)
        #expect(weeks[WeekStrip.reach] == (try Date("2026-11-09T00:00:00Z", strategy: .iso8601)))
    }

    @Test func anAsleepTaskDoesNotOpenItsCard() {
        #expect(!TaskRow.opens("asleep"))
        #expect(TaskRow.opens("idle") && TaskRow.opens("working") && TaskRow.opens("stopped"))
    }
}

/// The dock's one re-select rule: a sub-state goes back to its tab's root.
@Suite struct TabReselectTests {
    @MainActor @Test func aThreadGoesBackToTheAgentsListAndRootsStay() {
        #expect(TabReselect.root(for: .thread("a")) == .dadi)
        for page in [HomeView.Page.dadi, .planner, .ghar, .chaavi, .system] { #expect(TabReselect.root(for: page) == nil) }
    }

    @MainActor @Test func everyTabHasASlotInTheDock() {
        #expect(TabReselect.order.count == 5 && Set(TabReselect.order).count == 5)
        let reselect = TabReselect()
        reselect.fire(.chaavi)
        #expect(reselect.tick == 1 && reselect.tab == .chaavi)
    }

    @MainActor @Test func everyTabResetsItsSubStateBeforeItScrolls() {
        #expect(TabReselect.reset(tab: .dadi, page: .thread("a"), inSubState: false) == .agentsList)
        #expect(TabReselect.reset(tab: .dadi, page: .dadi, inSubState: false) == .none)
        #expect(TabReselect.reset(tab: .chaavi, page: .chaavi, inSubState: true) == .chaaviEverything)
        #expect(TabReselect.reset(tab: .ghar, page: .ghar, inSubState: true) == .gharEverywhere)
        #expect(TabReselect.reset(tab: .system, page: .system, inSubState: true) == .systemOverview)
        for tab in TabReselect.order { #expect(TabReselect.reset(tab: tab, page: tab.home, inSubState: false) == .none) }
        #expect(TabReselect.reset(tab: .planner, page: .planner, inSubState: true) == .none)
    }
}

/// A re-tap of the Agents tab goes back to the list, and the filter menu's choices are true counts of the list.
@Suite struct AgentsNavigationTests {
    @MainActor @Test func aReselectGoesBackToTheListTheSameWayTheBackButtonDoes() {
        let reset = TabReselect.reset(tab: .dadi, page: .thread("career"), inSubState: false)
        #expect(reset == .agentsList)
        #expect(TabReselect.root(for: .thread("career")) == .dadi)
    }

    private func entry(_ id: String, _ state: AgentState, unread: Int = 0) throws -> AgentEntry {
        let body = #"{"agent_id":"\#(id)","agent_name":"\#(id)","last_message":"hi","last_at":"2026-11-09T14:00:00-05:00","from_user":false,"unread":\#(unread),"read_seq":null}"#
        let thread = try ServiceJSON.decoder.decode(ThreadSummary.self, from: Data(body.utf8))
        return AgentEntry(id: id, name: id, icon: "clock", presence: Presence(state: state, activity: nil, waitingOn: [], standing: nil, since: nil), thought: nil, overdue: false, thread: thread)
    }

    @Test func eachFilterCountsExactlyTheAgentsItKeeps() throws {
        let entries = [try entry("a", .working, unread: 2), try entry("b", .waiting), try entry("c", .idle), try entry("d", .idle, unread: 1), try entry("e", .stopped)]
        #expect(AgentGroups.Filter.all.count(in: entries) == 5)
        #expect(AgentGroups.Filter.unread.count(in: entries) == 2)
        #expect(AgentGroups.Filter.working.count(in: entries) == 1)
        #expect(AgentGroups.Filter.waiting.count(in: entries) == 1)
        #expect(AgentGroups.Filter.idle.count(in: entries) == 2)
        #expect(AgentGroups.Filter.stopped.count(in: entries) == 1)
        #expect(entries.filter { AgentGroups.Filter.unread.keeps($0) }.map(\.id) == ["a", "d"])
    }
}
