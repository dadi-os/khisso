import SwiftUI

/// The landscape bar's choice of Week, Day or Month, a segmented control bound to the Planner's route.
struct PlannerViewPicker: View {
    @Binding var route: PlannerRoute

    /// The three views the landscape bar offers; internal, not private, because Xcode 26.6's compiler crashes generating
    /// the closure thunk for a private type bound through `Picker`.
    enum Choice: String, CaseIterable {
        case week = "Week", day = "Day", month = "Month"
    }

    private var choice: Choice {
        route.week ? .week : route.mode == .month ? .month : .day
    }

    var body: some View {
        Picker("Planner view", selection: Binding(get: { choice }, set: { next in choose(next) })) {
            ForEach(Choice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(width: 210)
        .sensoryFeedback(.pick, trigger: choice)
    }

    private func choose(_ next: Choice) {
        withAnimation(Motion.settle) {
            switch next {
            case .week: route.showWeek()
            case .day: route.show(.day)
            case .month: route.show(.month)
            }
        }
    }
}
