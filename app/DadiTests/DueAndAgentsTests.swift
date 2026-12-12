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

    private func entry(_ id: String, _ state: AgentState = .idle, thread: ThreadSummary? = nil) -> AgentEntry {
        AgentEntry(id: id, name: id, icon: "clock", presence: Presence(state: state, activity: nil, waitingOn: [], since: nil), thread: thread)
    }

    @Test func onlyUnreadPinsAndEveryoneElseIsOneListNewestFirst() throws {
        let entries = [
            entry("idle-old", thread: try thread("idle-old", at: "2026-11-02T10:00:00-05:00")),
            entry("unread-old", thread: try thread("unread-old", at: "2026-11-08T09:00:00-05:00", unread: 1)),
            entry("unread-working", .working, thread: try thread("unread-working", at: "2026-11-09T09:00:00-05:00", unread: 2)),
            entry("waiting", .waiting), entry("working", .working, thread: try thread("working", at: "2026-11-05T10:00:00-05:00")),
            entry("idle-new", thread: try thread("idle-new", at: "2026-11-09T14:00:00-05:00")), entry("idle-none"),
        ]
        let split = AgentGroups.split(entries, matching: "")
        #expect(split.pinned.map(\.id) == ["unread-working", "unread-old"], "working or waiting pins nothing; unread does, newest first")
        #expect(split.list.map(\.id) == ["idle-new", "working", "idle-old", "idle-none", "waiting"])
    }

    @Test func whatAnAgentIsDoingNeverMovesItsRow() throws {
        func order(_ state: AgentState) throws -> [String] {
            AgentGroups.split([entry("a", thread: try thread("a", at: "2026-11-09T14:00:00-05:00")), entry("b", state, thread: try thread("b", at: "2026-11-08T14:00:00-05:00")),
                               entry("c", thread: try thread("c", at: "2026-11-07T14:00:00-05:00"))], matching: "").list.map(\.id)
        }
        #expect(try order(.idle) == ["a", "b", "c"] && order(.working) == ["a", "b", "c"] && order(.waiting) == ["a", "b", "c"])
    }

    @Test func theSearchNarrowsBothHalves() throws {
        let entries = [entry("alpha", thread: try thread("alpha", at: "2026-11-09T14:00:00-05:00", unread: 1)), entry("alpine"), entry("beta", .working), entry("gamma")]
        #expect(AgentGroups.split(entries, matching: " ALP ").pinned.map(\.id) == ["alpha"])
        #expect(AgentGroups.split(entries, matching: " ALP ").list.map(\.id) == ["alpine"])
        #expect(AgentGroups.split(entries, matching: "zzz") == AgentGroups.Split(pinned: [], list: []))
    }

    @Test func showsTheTimeTodayThenTheDay() throws {
        #expect(AgentGroups.when(try Date("2026-11-08T20:00:00-05:00", strategy: .iso8601), now: now, calendar: calendar) == "Yesterday")
        #expect(AgentGroups.when(try Date("2026-11-09T14:05:00-05:00", strategy: .iso8601), now: now, calendar: calendar).contains("2:05"))
    }
}

/// What a thread's draft keeps and when it sends.
@Suite struct ThreadDraftTests {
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
        draft.reply(to: try ServiceJSON.verbatim.decode(DurableMessage.self, from: Data(json.utf8)))
        #expect(draft.quote?.seq == 4)
    }
}


/// The week rail pages by weeks and keeps the weekday; asleep tasks are inert.
@Suite struct WeekRailAndTaskTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    @Test func pagingToAnotherWeekKeepsTheSelectedWeekday() throws {
        let wednesday = try Date("2026-11-11T15:00:00Z", strategy: .iso8601)
        let nextMonday = try Date("2026-11-16T00:00:00Z", strategy: .iso8601)
        let next = try #require(WeekRail.day(in: nextMonday, keeping: wednesday, calendar: calendar))
        #expect(next == (try Date("2026-11-18T00:00:00Z", strategy: .iso8601)))
    }

    @Test func theRailReachesWeeksEitherSideOfThisOne() throws {
        let now = try Date("2026-11-11T15:00:00Z", strategy: .iso8601)
        let weeks = WeekRail.weeks(around: now, calendar: calendar)
        #expect(weeks.count == 2 * WeekRail.reach + 1)
        #expect(weeks[WeekRail.reach] == (try Date("2026-11-09T00:00:00Z", strategy: .iso8601)))
    }

    @Test func anAsleepTaskDoesNotOpenItsCard() {
        #expect(!HelperRow.opens("asleep"))
        #expect(HelperRow.opens("idle") && HelperRow.opens("working") && HelperRow.opens("stopped"))
    }
}

/// The dock's one re-select rule: a sub-state goes back to its tab's root.
@Suite struct TabReselectTests {
    @MainActor @Test func aThreadGoesBackToTheAgentsListAndRootsStay() {
        #expect(TabReselect.root(for: .thread("a")) == .dadi)
        for page in [HomeView.Page.dadi, .planner, .ghar, .chaavi, .system] { #expect(TabReselect.root(for: page) == nil) }
    }

    @MainActor @Test func aThreadSwapsForAnotherAtOnceSoItsHelpersDoNotLinger() {
        #expect(HomeView.Page.thread("a").swapsThread(for: .thread("b")))
        #expect(!HomeView.Page.thread("a").swapsThread(for: .thread("a")))
        #expect(!HomeView.Page.dadi.swapsThread(for: .thread("b")) && !HomeView.Page.thread("a").swapsThread(for: .dadi))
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
        #expect(TabReselect.reset(tab: .ghar, page: .ghar, inSubState: true) == .none)
        #expect(TabReselect.reset(tab: .system, page: .system, inSubState: true) == .systemOverview)
        for tab in TabReselect.order { #expect(TabReselect.reset(tab: tab, page: tab.home, inSubState: false) == .none) }
        #expect(TabReselect.reset(tab: .planner, page: .planner, inSubState: true) == .none)
    }
}

/// A re-tap of the Agents tab goes back to the list.
@Suite struct AgentsNavigationTests {
    @MainActor @Test func aReselectGoesBackToTheListTheSameWayTheBackButtonDoes() {
        let reset = TabReselect.reset(tab: .dadi, page: .thread("career"), inSubState: false)
        #expect(reset == .agentsList)
        #expect(TabReselect.root(for: .thread("career")) == .dadi)
    }
}
