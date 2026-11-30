import SwiftUI

/// The four ways to look at the Planner, chosen from the title menu in every orientation and remembered across launches.
/// Internal, not private, because Xcode 26.6's compiler crashes generating the closure thunk for a private type bound
/// through `Picker`.
enum PlannerView: String, CaseIterable, Hashable {
    case day = "Day"
    case week = "Week"
    case month = "Month"
    case checklist = "Checklist"

    var symbol: String {
        switch self {
        case .day: "calendar.day.timeline.left"
        case .week: "rectangle.split.7x1"
        case .month: "calendar"
        case .checklist: "checklist"
        }
    }
}

extension PlannerRoute {
    /// The view the route shows.
    var view: PlannerView {
        section == .checklist ? .checklist : week ? .week : mode == .month ? .month : .day
    }

    /// Where the Planner starts: the view Ankur last left it on (`rawValue` of `PlannerView`), else Day on today.
    init(remembered: String?) {
        self.init()
        switch remembered.flatMap(PlannerView.init(rawValue:)) {
        case .week?: showWeek()
        case .month?: show(.month)
        case .checklist?: showChecklist()
        case .day?, nil: break
        }
    }

    /// Shows `view`, on today.
    mutating func choose(_ view: PlannerView) {
        switch view {
        case .day: show(.day)
        case .week: showWeek()
        case .month: show(.month)
        case .checklist: showChecklist()
        }
    }
}
