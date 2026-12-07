import SwiftUI
@testable import Khisso

extension Scenes {
    /// The Planner in the states that judge it, in light and in dark: the day at one o'clock, a light day, a day with four
    /// all-day plans (two chips and `+2`) and the popover behind `+2`, an overnight plan at eleven at night (the day about to
    /// cross midnight) and on the next morning, a day with nothing, loading, failed, offline, a failed write, the accessibility
    /// sizes, and every popover: the Checklist (a past-due pile-up, all done, empty, a failed tick), Go to date, a plan (on,
    /// past, next, a call) and a task.
    @MainActor
    static func planner(_ services: Services) -> [Scene] {
        func shot(_ name: String, planner: String = "busy", hour: Int = 13, type: DynamicTypeSize? = nil, wait: TimeInterval = 7, both: Bool = true, @ViewBuilder _ view: @escaping () -> some View) -> [Scene] {
            let content = ScenarioHost(scenario: "normal", planner: planner) { view().dynamicTypeSize(type ?? .large) }
            let timed = AnyView(ClockHost(hour: hour) { content })
            let light = Scene(name: name, view: timed, wait: wait)
            return both ? [light, Scene(name: name + "Dark", view: AnyView(DarkHost { timed }), wait: wait)] : [light]
        }
        func page(_ open: PlannerOpen? = nil, offset: Int = 0, online: Bool = true) -> PlannerHost {
            PlannerHost(services: services, online: online, offset: offset, open: open)
        }
        let pages: [[Scene]] = [
            shot("plannerDay") { ShellHost(services: services, page: .planner) },
            shot("plannerFew", planner: "few") { ShellHost(services: services, page: .planner) },
            shot("plannerTight", both: false) { PlannerHost(services: services, scale: 26) },
            shot("plannerWide", both: false) { PlannerHost(services: services, scale: 132) },
            shot("plannerStates", planner: "states", hour: 14) { PlannerHost(services: services, scale: 52) },
            shot("plannerStatesPast", planner: "states", hour: 14) { PlannerHost(services: services, offset: -1, scale: 52) },
            shot("plannerStatesMore", planner: "states", hour: 14, wait: 8, both: false) { page(.more) },
            shot("plannerStatesPlan", planner: "states", hour: 14, wait: 8) { page(.plan("later1")) },
            shot("plannerStatesPlanMissed", planner: "states", hour: 14, wait: 8, both: false) { page(.plan("past7")) },
            shot("plannerStatesPlanDeclined", planner: "states", hour: 14, wait: 8, both: false) { page(.plan("later2")) },
            shot("plannerAllDay", planner: "allday") { ShellHost(services: services, page: .planner) },
            shot("plannerMore", planner: "allday", wait: 8) { page(.more) },
            shot("plannerNight", planner: "overnight", hour: 23) { ShellHost(services: services, page: .planner) },
            shot("plannerMorningAfter", planner: "overnight", hour: 1, both: false) { page(offset: 1) },
            shot("plannerTomorrow", both: false) { page(offset: 1) },
            shot("plannerEmpty", planner: "empty") { ShellHost(services: services, page: .planner) },
            shot("plannerLoading", planner: "hang", wait: 5) { ShellHost(services: services, page: .planner) },
            shot("plannerError", planner: "fail") { ShellHost(services: services, page: .planner) },
            shot("plannerOffline") { ShellHost(services: services, page: .planner, online: false) },
            shot("plannerAttendFailed", planner: "writefail", wait: 8, both: false) { page(.attend("lunch")) },
            shot("plannerType2", type: .accessibility2, both: false) { ShellHost(services: services, page: .planner) },
            shot("plannerType5", type: .accessibility5, both: false) { ShellHost(services: services, page: .planner) },
        ]
        let popovers: [[Scene]] = [
            shot("plannerDue", wait: 8) { page(.due) },
            shot("plannerDuePastDue", planner: "pastdue", wait: 8) { page(.due) },
            shot("plannerDueDone", planner: "done", wait: 8, both: false) { page(.due) },
            shot("plannerDueEmpty", planner: "empty", wait: 8, both: false) { page(.due) },
            shot("plannerDueTickFailed", planner: "writefail", wait: 8, both: false) { page(.tick("hw3")) },
            shot("plannerDueType2", type: .accessibility2, wait: 8, both: false) { page(.due) },
            shot("plannerGoTo", wait: 8) { page(.goTo) },
            shot("plannerGoToType2", type: .accessibility2, wait: 8, both: false) { page(.goTo) },
            shot("plannerPlan", wait: 8) { page(.plan("study")) },
            shot("plannerPlanPast", wait: 8, both: false) { page(.plan("lec")) },
            shot("plannerPlanNext", wait: 8, both: false) { page(.plan("lab")) },
            shot("plannerPlanCall", wait: 8, both: false) { page(.plan("advising")) },
            shot("plannerPlanAllDay", wait: 8, both: false) { page(.plan("weekend")) },
            shot("plannerTask", wait: 8) { page(.task("permit")) },
            shot("plannerSomeday") { SomedayHost(services: services, online: true, action: .none) },
        ]
        return (pages + popovers).flatMap { $0 }
    }
}
