import SwiftUI
@testable import Khisso

extension Scenes {
    /// Every landscape page on the simulator turned to landscape (956 by 440 pt on the 6.9-inch phone), in light and in dark: the shell with its rail, the Planner's Day, Week, Month and
    /// Someday, Ghar with a light's inspector, Chaavi with an open item, and System. Scenes mounted on a host stand in for the tab bar with a bottom inset of its height. The accessibility sizes show the page falling back to its portrait layout, which its landscape panes cannot fit.
    @MainActor
    static func landscape(_ services: Services) -> [Scene] {
        func shot(_ name: String, wait: TimeInterval = 8, dark: Bool = false, hour: Int = 13, type: DynamicTypeSize? = nil, @ViewBuilder _ view: @escaping () -> some View) -> Scene {
            let content = ScenarioHost(scenario: "normal") { view().dynamicTypeSize(type ?? .large) }
            let timed = AnyView(ClockHost(hour: hour) { content })
            return Scene(name: name, view: dark ? AnyView(DarkHost { timed }) : timed, wait: wait, landscape: true)
        }
        var week = PlannerRoute()
        week.showWeek()
        return [
            shot("landscapeAgents") { LandscapeShellHost(services: services, page: .dadi) },
            shot("landscapeAgentThread") { LandscapeShellHost(services: services, page: .thread("cse-431-specialist")) },
            shot("landscapePlannerDay") { LandscapeShellHost(services: services, page: .planner) },
            shot("landscapePlannerDayDark", dark: true) { LandscapeShellHost(services: services, page: .planner) },
            shot("landscapePlannerWeek") { LandscapeShellHost(services: services, page: .planner, route: week) },
            shot("landscapePlannerWeekDark", dark: true) { LandscapeShellHost(services: services, page: .planner, route: week) },
            shot("landscapePlannerChecklist") { LandscapeShellHost(services: services, page: .planner, route: PlannerRoute(remembered: "Checklist")) },
            shot("landscapePlannerMonth") { LandscapeShellHost(services: services, page: .planner, route: PlannerRoute(mode: .month)) },
            shot("landscapePlannerMonthDark", dark: true) { LandscapeShellHost(services: services, page: .planner, route: PlannerRoute(mode: .month)) },
            shot("landscapeSomeday", wait: 9) { SomedayHost(services: services, online: true, action: .none) },
            shot("landscapeGhar") { LandscapeShellHost(services: services, page: .ghar) },
            shot("landscapeGharLight") { GharLandscapeHost(services: services) },
            shot("landscapeGharLightDark", dark: true) { GharLandscapeHost(services: services) },
            shot("landscapeChaavi") { LandscapeShellHost(services: services, page: .chaavi) },
            shot("landscapeChaaviDark", dark: true) { LandscapeShellHost(services: services, page: .chaavi) },
            shot("landscapeSystem") { LandscapeShellHost(services: services, page: .system) },
            shot("landscapeSystemDark", dark: true) { LandscapeShellHost(services: services, page: .system) },
            shot("landscapeAgentsType1", type: .accessibility1) { LandscapeShellHost(services: services, page: .thread("cse-431-specialist")) },
            shot("landscapeAgentsType2", type: .accessibility2) { LandscapeShellHost(services: services, page: .thread("cse-431-specialist")) },
            shot("landscapePlannerDayType1", type: .accessibility1) { LandscapeShellHost(services: services, page: .planner) },
            shot("landscapePlannerDayType2", type: .accessibility2) { LandscapeShellHost(services: services, page: .planner) },
            shot("landscapeChaaviType1", type: .accessibility1) { LandscapeShellHost(services: services, page: .chaavi) },
            shot("landscapeChaaviType2", type: .accessibility2) { LandscapeShellHost(services: services, page: .chaavi) },
        ]
    }
}
