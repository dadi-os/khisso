import SwiftUI

/// The Planner's timeline in landscape, the one place its landscape views are chosen: the Week full screen, the Day as a
/// timeline beside what is on now and the Checklist, or the Month as a grid beside the chosen day's agenda.
struct PlannerLandscape: View {
    let actions: PlannerActions
    /// False while dadi is out of reach: every view shows the last answer.
    let online: Bool
    let route: PlannerRoute
    /// Bumped to scroll the Day to now.
    let scrollNow: Int
    /// Shows a day in the Day view.
    let openDay: (Date) -> Void

    var body: some View {
        if route.week {
            WeekView(actions: actions, online: online)
        } else if route.mode == .month {
            MonthLandscape(actions: actions, online: online, openDay: openDay)
        } else {
            DayLandscape(actions: actions, online: online, day: route.day ?? .now, scrollNow: scrollNow)
                .id(route.day)
        }
    }
}
