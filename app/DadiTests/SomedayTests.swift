import Foundation
import Testing
@testable import Khisso

/// Someday's pure rules, ported from thaali's `somedayAsk` and `somedayBoard` tests.
@MainActor
@Suite struct SomedayTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func day(_ d: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: d))! }

    @Test func theMessageQuotesTheTitleAndNamesTheDayInTheAppsWords() {
        #expect(SomedayAsks.message(title: "Organize the garage", day: day(27), calendar: calendar) == "Please schedule \"Organize the garage\" for Fri, Nov 27.")
    }

    @Test func aTitleIsOneLineWithNoNestedDoubleQuotes() {
        #expect(SomedayAsks.cleanTitle("Fix the \"front\" door\nand the  gate") == "Fix the 'front' door and the gate")
    }

    @Test func aVeryLongTitleIsCutWithAnEllipsis() {
        let cut = SomedayAsks.cleanTitle(String(repeating: "word ", count: 100))
        #expect(cut.count <= 160 && cut.hasSuffix("…"))
    }

    @Test func oneDropSendsOnceAndTheSameTaskAndDayWaits() {
        var guardState = SomedayAsks.Guard()
        let t0 = Date(timeIntervalSince1970: 0)
        let began172 = guardState.begin(task: "t1", dayKey: "2026-11-27", at: t0)
        #expect(began172)
        let began933 = guardState.begin(task: "t1", dayKey: "2026-11-27", at: t0 + 10)
        #expect(!began933)
        #expect(guardState.pendingDay(task: "t1", at: t0 + 10) == "2026-11-27")
    }

    @Test func anotherDayOrAnotherTaskGetsThrough() {
        var guardState = SomedayAsks.Guard()
        let t0 = Date(timeIntervalSince1970: 0)
        _ = guardState.begin(task: "t1", dayKey: "2026-11-27", at: t0)
        let began502 = guardState.begin(task: "t1", dayKey: "2026-11-28", at: t0 + 1)
        #expect(began502)
        let began112 = guardState.begin(task: "t2", dayKey: "2026-11-27", at: t0 + 1)
        #expect(began112)
    }

    @Test func aFailedAskAndAStaleOneCanTryAgain() {
        var guardState = SomedayAsks.Guard()
        let t0 = Date(timeIntervalSince1970: 0)
        _ = guardState.begin(task: "t1", dayKey: "2026-11-27", at: t0)
        guardState.release(task: "t1", dayKey: "2026-11-27")
        let began453 = guardState.begin(task: "t1", dayKey: "2026-11-27", at: t0 + 1)
        #expect(began453)
        let stale = t0 + SomedayAsks.ttl + 2
        #expect(guardState.pendingDay(task: "t1", at: stale) == nil)
        let began497 = guardState.begin(task: "t1", dayKey: "2026-11-27", at: stale)
        #expect(began497)
        #expect(SomedayAsks.ttl == 600)
    }

    @Test func theStripOffersSevenDaysFromTodayWithTheirWords() {
        let days = SomedayBoard.days(from: day(27).addingTimeInterval(15 * 3600), calendar: calendar)
        #expect(days.count == 7 && days.first == day(27))
        #expect(SomedayBoard.tile(days[0], now: day(27), calendar: calendar) == ("Today", "Nov 27"))
        #expect(SomedayBoard.tile(days[1], now: day(27), calendar: calendar) == ("Tomorrow", "Nov 28"))
        #expect(SomedayBoard.tile(days[2], now: day(27), calendar: calendar) == ("Sun", "Nov 29"))
    }

    @Test func searchMatchesEveryWordOfTheTitleOrKeeperIgnoringCase() {
        #expect(SomedayBoard.matches(title: "Renew passport", keeper: "health-specialist", query: ""))
        #expect(SomedayBoard.matches(title: "Renew passport", keeper: "health-specialist", query: "PASS renew"))
        #expect(SomedayBoard.matches(title: "Renew passport", keeper: "health-specialist", query: "health pass"))
        #expect(!SomedayBoard.matches(title: "Renew passport", keeper: nil, query: "health"))
    }
}
