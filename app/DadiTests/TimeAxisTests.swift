import Foundation
import Testing
@testable import Khisso

/// The Day's folded axis keeps busy time at its true scale and collapses long free stretches, never the time around Now.
struct TimeAxisTests {
    private func segment(_ startHour: Double, _ endHour: Double) -> PlannerLayout.Segment {
        let plan = Plan(id: "\(startHour)", title: "p", body: nil, rsvp: nil, startAt: .now, endAt: .now, allDay: false, timeZone: nil, attended: nil, place: nil, hub: nil, owner: "manual", notes: [])
        return PlannerLayout.Segment(block: plan, startMin: Int(startHour * 60), endMin: Int(endHour * 60))
    }

    @Test func aLongFreeStretchFoldsAndShortOnesDoNot() {
        let axis = TimeAxis(segments: [segment(9, 10), segment(11, 12), segment(17, 18)], nowMinute: nil, scale: 1, inset: 0, foldHeight: 40)
        #expect(axis.folds.map(\.free) == [540, 300, 360])
        #expect(axis.folds[1] == TimeAxis.Fold(start: 12 * 60 + 30, end: 16 * 60 + 30, free: 300))
        #expect(!axis.folds(10 * 60, 11 * 60))
    }

    @Test func foldedMinutesCostTheBandNotTheirLength() {
        let axis = TimeAxis(segments: [segment(9, 10), segment(17, 18)], nowMinute: nil, scale: 1, inset: 0, foldHeight: 40)
        let head = axis.folds[0]
        #expect(axis.y(head.start) == 0)
        #expect(axis.y(head.end) == 40)
        #expect(abs(axis.y(9 * 60) - 70) < 0.001)
        #expect(axis.y(10 * 60) - axis.y(9 * 60) == 60)
        #expect(axis.isFolded(3 * 60))
        #expect(!axis.isFolded(9 * 60))
    }

    @Test func nowKeepsItsWindowOpen() {
        let now = 14 * 60
        let axis = TimeAxis(segments: [segment(19, 20)], nowMinute: now, scale: 1, inset: 0)
        #expect(!axis.isFolded(now))
        #expect(!axis.isFolded(now - TimeAxis.nowBefore))
        #expect(!axis.isFolded(now + TimeAxis.nowAfter))
        #expect(axis.isFolded(now + TimeAxis.nowAfter + TimeAxis.edge + 1))
    }

    @Test func aDayWithNothingIsOneBand() {
        let axis = TimeAxis(segments: [], nowMinute: nil, scale: 1, inset: 0, foldHeight: 44)
        #expect(axis.folds == [TimeAxis.Fold(start: 0, end: 1440, free: 1440)])
        #expect(axis.height == 44)
    }

    @Test func theLastViewComesBackFromItsRawValue() {
        #expect(PlannerRoute(remembered: "Checklist").view == .checklist)
        #expect(PlannerRoute(remembered: "Month").view == .month)
        #expect(PlannerRoute(remembered: "Week").view == .week)
        #expect(PlannerRoute(remembered: "nonsense").view == .day)
        #expect(PlannerRoute(remembered: nil).isRoot())
    }
}
