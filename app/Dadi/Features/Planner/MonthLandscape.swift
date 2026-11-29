import SwiftUI

/// The Month in landscape: the month grid on the left and the chosen day's agenda, with its plans and tasks, on the right, so
/// the agenda needs no scrolling past the grid.
struct MonthLandscape: View {
    let actions: PlannerActions
    let online: Bool
    /// Shows a day in the Day view.
    let openDay: (Date) -> Void

    var body: some View {
        MonthView(actions: actions, online: online, openDay: openDay, split: true)
    }
}
