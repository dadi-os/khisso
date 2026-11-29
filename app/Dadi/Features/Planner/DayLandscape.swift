import SwiftUI

/// The Day in landscape, after thaali's Day with its rail: the hour grid on the left and, on the right, what is on now and next
/// over the Checklist, so the day and its tasks are read together.
struct DayLandscape: View {
    let actions: PlannerActions
    /// False while dadi is out of reach: what shows is the last answer.
    let online: Bool
    /// The day the timeline opens on.
    let day: Date
    /// Bumped to bring the timeline to now.
    let scrollNow: Int

    var body: some View {
        SplitPane(leadingShare: 0.6) {
            DayView(actions: actions, online: online, day: day, scrollNow: scrollNow)
        } trailing: {
            VStack(spacing: Spacing.x2) {
                NowNextCards(actions: actions, online: online)
                    .padding(.horizontal, Spacing.x4)
                ChecklistView(actions: actions, online: online)
            }
            .padding(.top, Spacing.x1)
        }
    }
}
