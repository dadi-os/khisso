import Foundation

/// The plan row's heights and today's timed plans, as thaali's `widget.ts` has them: PlanRow and the month agenda size their
/// rows by these, and the watch relay sends today's plans. Khisso draws no Planner widget, so the widget's window, free rows
/// and recap are not here.
enum WidgetLogic {
    static let planHeight: CGFloat = 56
    static let currentHeight: CGFloat = 64
    static let gap: CGFloat = 2

    /// Today's plans the widget shows: timed, with a start and an end, overlapping `day`, earliest first.
    static func tilePlans(_ plans: [Plan], on day: Date, calendar: Calendar = .current) -> [Plan] {
        let from = calendar.startOfDay(for: day)
        let to = calendar.date(byAdding: .day, value: 1, to: from)!
        return plans
            .filter { plan in
                guard !plan.allDay, let end = plan.endAt else { return false }
                return plan.startAt < to && end > from
            }
            .sorted { $0.startAt < $1.startAt }
    }
}
