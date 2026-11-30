import SwiftUI
@testable import Khisso

extension Scenes {
    /// The redesigned Planner in the states that judge it: Day with a live Now card, a light day, a day between plans, a
    /// day done, a day with nothing, dark, the Checklist and Month at accessibility sizes, and the Week in dark.
    @MainActor
    static func planner(_ services: Services) -> [Scene] {
        func shot(_ name: String, planner: String = "busy", dark: Bool = false, hour: Int = 13, type: DynamicTypeSize? = nil, wait: TimeInterval = 7, @ViewBuilder _ view: @escaping () -> some View) -> Scene {
            let content = ScenarioHost(scenario: "normal", planner: planner) { view().dynamicTypeSize(type ?? .large) }
            let timed = AnyView(ClockHost(hour: hour) { content })
            return Scene(name: name, view: dark ? AnyView(DarkHost { timed }) : timed, wait: wait)
        }
        return [
            shot("riverNow") { ShellHost(services: services, page: .planner) },
            shot("riverNowDark", dark: true) { ShellHost(services: services, page: .planner) },
            shot("riverFew", planner: "few") { ShellHost(services: services, page: .planner) },
            shot("riverFewDark", planner: "few", dark: true) { ShellHost(services: services, page: .planner) },
            shot("riverDone", planner: "done") { ShellHost(services: services, page: .planner) },
            shot("riverNight", planner: "few", hour: 23) { ShellHost(services: services, page: .planner) },
            shot("riverType2", type: .accessibility2) { ShellHost(services: services, page: .planner) },
            shot("riverType5", type: .accessibility5) { ShellHost(services: services, page: .planner) },
            shot("riverOffline") { ShellHost(services: services, page: .planner, online: false) },
            shot("riverMonthType2", type: .accessibility2) { PlannerHost(services: services, route: PlannerRoute(mode: .month)) },
            shot("riverChecklistType2", type: .accessibility2) { PlannerSheetHost(services: services, checklist: true) },
            shot("riverChecklistDark", dark: true) { PlannerSheetHost(services: services, checklist: true) },
            shot("riverTaskSheet", wait: 8) { PlannerSheetHost(services: services, checklist: true, pick: .task("permit")) },
            shot("riverPlanSheet", wait: 8) { PlannerSheetHost(services: services, pick: .plan("study")) },
        ]
    }
}
