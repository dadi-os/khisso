import Foundation
import Testing
@testable import Khisso

/// A clock a test moves by hand.
@MainActor
private final class Hands {
    var at: Date
    init(_ at: Date) { self.at = at }

    /// A Planner clock reading these hands in Detroit.
    func clock() -> PlannerClock {
        PlannerClock(read: { [self] in MainActor.assumeIsolated { at } }, calendar: { Day.calendar })
    }
}

/// What is on and what is next, decided once for the page and the watch.
struct DayStandingTests {
    @Test func nowAndNextAreTheKeptTimedPlansOnAndComing() {
        let plans = [Day.plan("later", "16:00", "17:00"), Day.plan("past", "09:00", "10:00"), Day.plan("now", "11:30", "12:30"), Day.plan("skipped", "13:00", "14:00", rsvp: .no), Day.plan("next", "14:00", "15:00")]
        let standing = DayStanding(plans, now: Day.noon)
        #expect(standing.current?.id == "now" && standing.next?.id == "next")
    }

    @Test func aDeclinedAnAllDayAndAnEndlessPlanAreNeverOnOrNext() {
        let plans = [Day.plan("declined", "11:30", "12:30", rsvp: .no), Day.plan("allday", "00:00", "23:59", allDay: true), Day.plan("loose", "13:00", nil)]
        let standing = DayStanding(plans, now: Day.noon)
        #expect(standing.current == nil && standing.next == nil)
    }

    @Test func whenTheDayIsOverNothingIsOnOrNext() {
        let standing = DayStanding([Day.plan("a", "09:00", "10:00"), Day.plan("b", "14:00", "15:00")], now: Day.at("18:00"))
        #expect(standing.current == nil && standing.next == nil)
    }

    @Test func aPlanIsOnFromItsStartUntilItsEnd() {
        let plan = Day.plan("a", "11:00", "12:00")
        #expect(DayStanding([plan], now: Day.at("11:00")).current?.id == "a")
        #expect(DayStanding([plan], now: Day.at("12:00")).current == nil)
    }

    @Test func theWatchReadsTheSameRule() {
        let blocks = [
            WatchSnapshot.Block(id: "now", title: "now", startAt: Day.at("11:30"), endAt: Day.at("12:30"), declined: false),
            WatchSnapshot.Block(id: "skipped", title: "skipped", startAt: Day.at("13:00"), endAt: Day.at("14:00"), declined: true),
            WatchSnapshot.Block(id: "next", title: "next", startAt: Day.at("14:00"), endAt: Day.at("15:00"), declined: false),
        ]
        let standing = DayStanding(blocks, now: Day.noon)
        #expect(standing.current?.id == "now" && standing.next?.id == "next")
    }
}

/// One day derived once: what is pinned, the blocks, the task groups, what is left, the free time and the day's line.
struct PlannerDayTests {
    private let calendar = Day.calendar

    private func day(_ plans: [Plan] = [], tasks: [PlanTask]? = nil, on date: Date = Day.noon, now: Date = Day.noon) -> PlannerDay {
        PlannerDay(day: date, plans: plans, tasks: tasks, now: now, calendar: calendar)
    }

    @Test func allDayPlansArePinnedTwoAsChipsAndTheRestFolded() {
        let trip = Plan(id: "trip", title: "trip", body: nil, rsvp: nil, startAt: Day.at("00:00", "2026-11-14"), endAt: Day.at("23:59", "2026-11-16"), allDay: true, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        let plans = [Day.plan("c", "00:00", "23:59", allDay: true), trip, Day.plan("b", "00:00", "23:59", allDay: true), Day.plan("timed", "09:00", "10:00"), Day.plan("tomorrow", "00:00", "23:59", allDay: true, date: "2026-11-16")]
        let shown = day(plans)
        #expect(shown.pinned.map(\.id) == ["trip", "b", "c"])
        #expect(shown.chips.map(\.id) == ["trip", "b"] && shown.folded.map(\.id) == ["c"])
        #expect(shown.segments.map(\.block.id) == ["timed"])
        #expect(PlanFilter.spanRange(trip, calendar: calendar) == "Nov 14 – 16")
    }

    @Test func anOvernightPlanIsABlockOnBothDaysClippedToEach() throws {
        let movie = Plan(id: "movie", title: "movie", body: nil, rsvp: nil, startAt: Day.at("22:30"), endAt: Day.at("01:15", "2026-11-16"), allDay: false, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        let first = try #require(day([movie]).segments.first)
        #expect(first.startMin == 22 * 60 + 30 && first.endMin == 1440)
        let second = try #require(day([movie], on: Day.at("12:00", "2026-11-16")).segments.first)
        #expect(second.startMin == 0 && second.endMin == 75)
        #expect(day([movie]).pinned.isEmpty)
    }

    @Test func aTimedPlanCoveringTheWholeDayIsPinnedThatDayOnly() {
        let retreat = Plan(id: "retreat", title: "retreat", body: nil, rsvp: nil, startAt: Day.at("18:00", "2026-11-14"), endAt: Day.at("10:00", "2026-11-16"), allDay: false, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        #expect(day([retreat]).pinned.map(\.id) == ["retreat"] && day([retreat]).segments.isEmpty)
        let before = day([retreat], on: Day.at("12:00", "2026-11-14"))
        #expect(before.pinned.isEmpty && before.segments.first?.startMin == 18 * 60)
    }

    @Test func aPlanWithNoEndIsNotDrawnOnADay() {
        #expect(day([Day.plan("loose", "09:00", nil)]).isEmpty)
    }

    @Test func nowAndNextAreSaidOnlyOnToday() {
        let plans = [Day.plan("now", "11:30", "12:30"), Day.plan("next", "14:00", "15:00"), Day.plan("later", "16:00", "17:00")]
        let today = day(plans)
        #expect(today.isToday && today.standing?.current?.id == "now" && today.standing?.next?.id == "next")
        #expect(plans.map { today.state(of: $0) } == [.now, .next, .later])
        let tomorrow = day([Day.plan("a", "09:00", "10:00", date: "2026-11-16")], on: Day.at("12:00", "2026-11-16"))
        #expect(!tomorrow.isToday && tomorrow.standing == nil)
    }

    @Test func theNeedleSaysTheTimeWhatIsOnAndWhatIsNext() {
        let plans = [Day.plan("now", "11:30", "12:30", title: "Study block"), Day.plan("next", "14:00", "15:00", title: "Lab")]
        let words = day(plans).needleWords(calendar: calendar).replacingOccurrences(of: "\u{202f}", with: " ")
        #expect(words == "Now, 12:00 PM. Study block until 12:30 PM. Next, Lab at 2:00 PM")
        let over = day(plans, now: Day.at("18:00")).needleWords(calendar: calendar).replacingOccurrences(of: "\u{202f}", with: " ")
        #expect(over == "Now, 6:00 PM")
    }

    @Test func freeTimeCountsGapsOfThirtyMinutesBetweenKeptPlans() {
        let plans = [Day.plan("a", "09:00", "10:00"), Day.plan("b", "10:20", "11:00"), Day.plan("declined", "11:00", "13:00", rsvp: .no), Day.plan("c", "13:00", "14:00")]
        #expect(day(plans).free == 2 * 3600)
        #expect(day([Day.plan("a", "09:00", "10:00")]).free == 0)
    }

    @Test func pastDueIsWhatYaadFlagsOrWhatClosedBeforeTheDay() {
        let tasks = [
            Day.task("flagged", closes: Day.at("11:00"), pastDue: true),
            Day.task("old", closes: Day.at("23:59", "2026-11-12")),
            Day.task("today", closes: Day.at("17:00")),
            Day.task("ticked", closes: Day.at("09:00"), done: true),
            Day.task("someday", closes: nil),
        ]
        let shown = day(tasks: tasks)
        #expect(Set(shown.groups.pastDue.map(\.id)) == ["flagged", "old"])
        #expect(shown.groups.open.map(\.id) == ["today"] && shown.groups.done.map(\.id) == ["ticked"])
        #expect(shown.total == 4 && shown.done == 1 && shown.left == 3 && shown.hasPastDue && shown.tasksRead)
    }

    @Test func theCountIsUnknownUntilTheTasksAreRead() {
        let shown = day()
        #expect(!shown.tasksRead && shown.left == 0 && shown.total == 0)
    }

    @Test func aTickedRowStaysInItsGroupWhileTheCountMoves() {
        let task = Day.task("a", closes: Day.at("17:00"))
        let shown = PlannerDay(day: Day.noon, plans: [], tasks: [task.marked(done: true)], placed: [task], now: Day.noon, calendar: calendar)
        #expect(shown.groups.open.map(\.id) == ["a"] && shown.left == 0 && shown.done == 1)
    }

    @Test func theDayInALineNamesPlansFreeTimeAndWhatIsDue() {
        let plans = [Day.plan("a", "09:00", "10:00"), Day.plan("b", "12:00", "13:00"), Day.plan("c", "13:00", "14:00"), Day.plan("declined", "15:00", "16:00", rsvp: .no)]
        let tasks = [Day.task("t1", closes: Day.at("17:00")), Day.task("t2", closes: Day.at("18:00"))]
        #expect(day(plans, tasks: tasks).summary == "3 plans · \(Phrase.duration(2 * 3600)) free · 2 due")
        #expect(day([Day.plan("a", "09:00", "10:00")]).summary == "1 plan")
        #expect(day().summary == nil)
    }
}

/// The marks the rail and Go to date carry.
struct DateMarkTests {
    private let calendar = Day.calendar

    @Test func aDayIsMarkedForKeptPlansAndForOpenTasksClosingOnIt() {
        let days = ["2026-11-14", "2026-11-15", "2026-11-16", "2026-11-17"].map(Day.midnight)
        let plans = [Day.plan("a", "09:00", "10:00"), Day.plan("declined", "09:00", "10:00", rsvp: .no, date: "2026-11-16")]
        let horizon = [
            Day.task("late", closes: Day.at("09:00", "2026-11-14")),
            Day.task("soon", closes: Day.at("17:00")),
            Day.task("soon2", closes: Day.at("23:59")),
            Day.task("done", closes: Day.at("17:00", "2026-11-16"), done: true),
            Day.task("someday", closes: nil),
        ]
        let marks = DateMark.marks(days: days, plans: plans, horizon: horizon, now: Day.noon, calendar: calendar)
        #expect(marks[days[0]] == DateMark(plans: false, due: 1, late: true))
        #expect(marks[days[1]] == DateMark(plans: true, due: 2, late: false))
        #expect(marks[days[2]] == nil && marks[days[3]] == nil)
    }

    @Test func aMultiDayPlanMarksEachOfItsDays() {
        let trip = Plan(id: "trip", title: "trip", body: nil, rsvp: nil, startAt: Day.at("00:00", "2026-11-21"), endAt: Day.at("23:59", "2026-11-22"), allDay: true, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        let days = ["2026-11-20", "2026-11-21", "2026-11-22", "2026-11-23"].map(Day.midnight)
        let marks = DateMark.marks(days: days, plans: [trip], horizon: [], now: Day.noon, calendar: calendar)
        #expect(days.map { marks[$0]?.plans ?? false } == [false, true, true, false])
    }

    @Test func aMarkSaysItselfForVoiceOver() {
        #expect(DateMark(plans: true, due: 2, late: false).spoken == ", has plans, 2 due")
        #expect(DateMark(plans: false, due: 1, late: true).spoken == ", 1 past due")
        #expect(DateMark().spoken.isEmpty)
    }
}

/// The one clock: it moves on the minute, and its day changes only at midnight.
@MainActor struct PlannerClockTests {
    @Test func theNextTickIsTheNextMinuteBoundary() {
        #expect(PlannerClock.nextTick(after: Day.at("12:00").addingTimeInterval(17)) == Day.at("12:01"))
        #expect(PlannerClock.nextTick(after: Day.at("23:59").addingTimeInterval(59.5)) == Day.at("00:00", "2026-11-16"))
        #expect(PlannerClock.nextTick(after: Day.at("12:00")) == Day.at("12:01"))
    }

    @Test func aTickMovesNowAndTheDayOnlyAtMidnight() {
        let hands = Hands(Day.at("23:58"))
        let clock = hands.clock()
        #expect(clock.today == Day.midnight("2026-11-15"))
        hands.at = Day.at("23:59")
        clock.tick()
        #expect(clock.now == Day.at("23:59") && clock.today == Day.midnight("2026-11-15"))
        hands.at = Day.at("00:00", "2026-11-16")
        clock.tick()
        #expect(clock.today == Day.midnight("2026-11-16"))
    }
}

/// The timeline's measure.
struct TimelineMetricsTests {
    @Test func aMinuteSitsOnItsHourAndNowLandsAThirdOfTheWayDown() {
        let metrics = TimelineMetrics(size: .large)
        #expect(metrics.hour == TimelineMetrics.defaultHour)
        #expect(metrics.y(60) - metrics.y(0) == metrics.hour)
        #expect(metrics.offset(showing: 13 * 60, viewport: 600) == metrics.y(13 * 60) - 200)
        #expect(metrics.offset(showing: 10, viewport: 600) == 0)
        #expect(TimelineMetrics(size: .accessibility2).hour > metrics.hour)
    }

    @Test func aPinchKeepsTheTimeUnderTheFingersAndStaysInRange() {
        let before = TimelineMetrics(size: .large, base: 44)
        let minute = before.minute(at: 500 + 180)
        let after = TimelineMetrics(size: .large, base: 88)
        let offset = after.offset(keeping: minute, at: 180)
        #expect(abs(after.minute(at: offset + 180) - minute) < 0.001)
        #expect(TimelineMetrics.clamped(5) == TimelineMetrics.range.lowerBound && TimelineMetrics.clamped(500) == TimelineMetrics.range.upperBound)
        #expect(TimelineMetrics.range.contains(TimelineMetrics.defaultHour))
        #expect(after.offset(keeping: 0, at: 300) == 0)
    }

    @Test func aShortPlanKeepsATappableHeightAtEveryScale() {
        for base in [TimelineMetrics.range.lowerBound, TimelineMetrics.defaultHour, TimelineMetrics.range.upperBound] {
            let metrics = TimelineMetrics(size: .large, base: base)
            #expect(CGFloat(metrics.minimumMinutes) * metrics.hour / 60 >= TimelineMetrics.minimumBlock)
        }
        #expect(TimelineMetrics(size: .large, base: 132).minimumMinutes < 15)
    }

    @Test func thePagerReachesEveryDayOfTheRailsWeeks() {
        let days = DayTimeline.days(around: Day.noon, calendar: Day.calendar)
        #expect(days.count == (2 * WeekRail.reach + 1) * 7)
        #expect(days.contains(Day.midnight("2026-11-15")) && Day.calendar.component(.weekday, from: days[0]) == 2)
        #expect(Set(days).count == days.count)
    }
}

extension Recorded {
/// The page's model: the shown day, midnight, the one window and what each move reads.
@MainActor struct PlannerModelTests {
    private func model(_ hands: Hands, reply: String = #"{"items":[]}"#, status: Int = 200) -> PlannerModel {
        let store = PlannerStore(yaad: YaadClient(session: Recording.session(status: status, reply: reply)))
        let actions = PlannerActions(store: store, notices: Notices(), clock: hands.clock(), message: { _, _ in }, reachable: { _ in true }, nameOf: { $0 })
        return PlannerModel(store: store, actions: actions)
    }

    @Test func aPageFollowingTodayRollsOverAtMidnight() {
        let hands = Hands(Day.at("23:59"))
        let model = model(hands)
        #expect(model.selection == nil && model.day == Day.midnight("2026-11-15"))
        hands.at = Day.at("00:00", "2026-11-16")
        model.clock.tick()
        #expect(model.day == Day.midnight("2026-11-16") && model.shown.isToday)
    }

    @Test func aPageOnAnotherDayStaysThereAtMidnightAndTodayFollowsAgain() {
        let hands = Hands(Day.at("23:59"))
        let model = model(hands)
        model.show(Day.at("15:00", "2026-11-18"))
        #expect(model.selection == Day.midnight("2026-11-18"))
        hands.at = Day.at("00:00", "2026-11-16")
        model.clock.tick()
        #expect(model.day == Day.midnight("2026-11-18") && !model.shown.isToday)
        model.show(Day.at("09:00", "2026-11-16"))
        #expect(model.selection == nil)
        model.show(Day.at("09:00", "2026-11-17"))
        model.showToday()
        #expect(model.selection == nil && model.day == Day.midnight("2026-11-16"))
    }

    @Test func anOvernightPlanIsOnAcrossMidnight() {
        let hands = Hands(Day.at("23:30"))
        let movie = Plan(id: "movie", title: "movie", body: nil, rsvp: nil, startAt: Day.at("22:30"), endAt: Day.at("01:15", "2026-11-16"), allDay: false, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        let clock = hands.clock()
        #expect(PlannerDay(day: clock.today, plans: [movie], tasks: nil, now: clock.now, calendar: Day.calendar).standing?.current?.id == "movie")
        hands.at = Day.at("00:30", "2026-11-16")
        clock.tick()
        let after = PlannerDay(day: clock.today, plans: [movie], tasks: nil, now: clock.now, calendar: Day.calendar)
        #expect(after.standing?.current?.id == "movie" && after.segments.first?.startMin == 0)
    }

    @Test func oneWindowCoversTheMonthsWeeksAndAWeekEachSide() {
        let window = PlannerModel.window(for: Day.noon, calendar: Day.calendar)
        #expect(window.start == Day.midnight("2026-10-19") && window.end == Day.midnight("2026-12-14"))
    }

    @Test func theFirstReadIsOnePlansReadAndTwoTaskReads() async {
        let model = model(Hands(Day.noon))
        await model.reload()
        #expect(Recording.seen.map(\.path).sorted() == ["/planner/plans", "/planner/tasks", "/planner/tasks"])
        #expect(Recording.seen.contains { $0.body.contains("2026-11-15") } && Recording.seen.contains { $0.body.contains("2026-12-13") })
        #expect(model.loaded && model.plansError == nil && model.shown.tasksRead && model.covers(Day.noon))
    }

    @Test func movingADayInsideTheWindowReadsOnlyThatDaysTasks() async {
        let model = model(Hands(Day.noon))
        await model.reload()
        Recording.seen = []
        model.show(Day.at("12:00", "2026-11-16"))
        #expect(!model.shown.tasksRead)
        await model.loadDay()
        #expect(Recording.seen.map(\.path) == ["/planner/tasks"] && Recording.seen[0].body.contains("2026-11-16"))
        #expect(model.shown.tasksRead)
    }

    @Test func leavingTheWindowReadsANewOne() async {
        let model = model(Hands(Day.noon))
        await model.reload()
        Recording.seen = []
        model.show(Day.at("12:00", "2027-02-10"))
        #expect(!model.covers(model.day))
        await model.loadDay()
        #expect(Recording.seen.count == 3 && model.covers(model.day))
    }

    @Test func aFailedFirstReadSaysWhyAndKeepsNothing() async {
        let model = model(Hands(Day.noon), reply: #"{"error":{"type":"boom","message":"boom"}}"#, status: 500)
        await model.reload()
        #expect(!model.loaded && model.plansError?.contains("boom") == true && model.tasksError != nil && !model.shown.tasksRead)
    }

    @Test func aTickPostsANoticeWithUndoAndMovesTheCountAtOnce() async {
        let store = PlannerStore(yaad: YaadClient(session: Recording.session(reply: #"{"task_id":"t","done":true}"#)))
        let notices = Notices()
        let actions = PlannerActions(store: store, notices: notices, clock: Hands(Day.noon).clock(), message: { _, _ in }, reachable: { _ in true }, nameOf: { $0 })
        let task = Day.task("t", closes: Day.at("17:00"))
        actions.tick(task, done: true)
        #expect(actions.ticker.isDone(task))
        #expect(PlannerDay(day: Day.noon, plans: [], tasks: actions.ticker.shown([task]), placed: actions.ticker.placed([task]), now: Day.noon, calendar: Day.calendar).left == 0)
        #expect(notices.recent.contains { $0.key == "task-done-t" && $0.action?.title == "Undo" })
        try? await Task.sleep(for: .milliseconds(300))
    }
}
}
