import SwiftUI
import UIKit
@testable import Khisso

/// A scene: a name and the view to mount.
struct Scene {
    let name: String
    let view: AnyView
    var wait: TimeInterval?
    /// True when the simulator is turned to landscape for the scene, as the phone is turned in the hand.
    var landscape = false
    /// Taps and typing after the first shot, each followed by a shot of its own.
    var steps: [Step] = []
}

/// One tap (an accessibility label, or an alert's button title), optional text for the alert's field, and the shot after it.
struct Step {
    var tap: String
    var text: String?
    /// Text typed into the field that has the keyboard, in place of a tap.
    var typing: String?
    let shot: String
    var wait: TimeInterval = 1.5
}

enum Scenes {
    /// The Someday sheet over the checklist, with `planner` as the fixture mode.
    @MainActor
    static func someday(_ services: Services, planner: String = "busy", online: Bool = true, action: SomedayAction = .none) -> some View {
        ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: planner) { SomedayHost(services: services, online: online, action: action) } }
    }

    @MainActor
    static func all(_ services: Services) -> [Scene] {
        [
            Scene(name: "warmup", view: AnyView(Color.clear)),
            Scene(name: "dadi", view: AnyView(ShellHost(services: services, page: .dadi))),
            Scene(name: "routerOpen", view: AnyView(RouterHost(services: services, words: "Move the rent reminder to the 28th", send: false, compose: true)), wait: 4),
            Scene(name: "routerDraft", view: AnyView(RouterHost(services: services, words: "Move the rent reminder to the 28th", send: false, compose: false)), wait: 3),
            Scene(name: "routerRouting", view: AnyView(RouterHost(services: services, words: "Move the rent reminder to the 28th", send: true, compose: false, mode: "hang")), wait: 3),
            Scene(name: "routerSent", view: AnyView(RouterHost(services: services, words: "Move the rent reminder to the 28th", send: true, compose: false)), wait: 1.2),
            Scene(name: "routerFailed", view: AnyView(RouterHost(services: services, words: "Move the rent reminder to the 28th", send: true, compose: false, mode: "fail")), wait: 4),
            Scene(name: "toastRouted", view: AnyView(RouterHost(services: services, words: "", send: false, compose: false, toast: Toast(key: "routed", title: "Sent to finance-specialist", detail: "Move the rent reminder to the 28th.", symbol: "checkmark.circle.fill"))), wait: 3),
            Scene(name: "threadRouting", view: AnyView(ShellHost(services: services, page: .thread("cse-431-specialist"), routing: true)), wait: 8),
            Scene(name: "taskSheetBrowser", view: AnyView(ScenarioHost(scenario: "normal") { TaskSheetHost(services: services, kind: "browser", status: "paused") })),
            Scene(name: "taskSheetTerminal", view: AnyView(ScenarioHost(scenario: "normal") { TaskSheetHost(services: services, kind: "terminal", status: "working") })),
            Scene(name: "systemAsking", view: AnyView(ScenarioHost(scenario: "asking") { ShellHost(services: services, page: .system) })),
            Scene(name: "dadiDrawer", view: AnyView(AgentsDrawerHost(services: services))),
            Scene(name: "agentSheet", view: AnyView(AgentSheetHost(services: services)), wait: 4, steps: [
                Step(tap: "Stop", shot: "agentStopConfirm", wait: 1),
                Step(tap: "Stop", shot: "agentStopped", wait: 2),
            ]),
            Scene(name: "agentSheetFull", view: AnyView(AgentSheetHost(services: services, tall: true)), wait: 5),
            Scene(name: "agentsOffline", view: AnyView(ComposeHost(services: services, online: false))),
            Scene(name: "threadPreloaded", view: AnyView(PreloadedThreadHost(services: services, agentId: "fliks-gg-project-manager")), wait: 8),
            Scene(name: "composerForms", view: AnyView(ComposerHost()), wait: 3),
            Scene(name: "threadComposing", view: AnyView(ShellHost(services: services, page: .thread("cse-431-specialist"))), wait: 7, steps: [Step(tap: "Message cse-431-specialist", shot: "threadComposingOpen", wait: 2)]),
            Scene(name: "thread", view: AnyView(ShellHost(services: services, page: .thread("cse-431-specialist")))),
            Scene(name: "plannerDay", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { ShellHost(services: services, page: .planner) } }), wait: 7),
            Scene(name: "plannerDayChecklist", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, checklist: true) } }), wait: 6),
            Scene(name: "plannerDaySomeday", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, checklist: true, pick: .someday) } }), wait: 8),
            Scene(name: "plannerMonth", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerHost(services: services, route: PlannerRoute(mode: .month)) } }), wait: 6),
            Scene(name: "plannerDrawer", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerDrawerHost(services: services) } }), wait: 5),
            Scene(name: "plannerOffline", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { ShellHost(services: services, page: .planner, online: false) } }), wait: 6),
            Scene(name: "plannerEmptyChecklist", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: "empty") { PlannerSheetHost(services: services, checklist: true) } }), wait: 6),
            Scene(name: "plannerDoneChecklist", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: "done") { PlannerSheetHost(services: services, checklist: true) } }), wait: 6),
            Scene(name: "plannerEmpty", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: "empty") { ShellHost(services: services, page: .planner) } }), wait: 6),
            Scene(name: "plannerError", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: "fail") { ShellHost(services: services, page: .planner) } }), wait: 6),
            Scene(name: "plannerDone", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: "done") { ShellHost(services: services, page: .planner) } }), wait: 6),
            Scene(name: "plannerSheet", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, pick: .plan("study")) } }), wait: 7),
            Scene(name: "plannerSheetPast", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, pick: .plan("lec")) } }), wait: 7),
            Scene(name: "plannerSheetNext", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, pick: .plan("lab")) } }), wait: 7),
            Scene(name: "plannerTaskSheet", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, checklist: true, pick: .task("permit")) } }), wait: 7),
            Scene(name: "plannerDayCard", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, mode: .month, pick: .day(0)) } }), wait: 7),
            Scene(name: "plannerDayDark", view: AnyView(DarkHost { ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, checklist: true) } } }), wait: 6),
            Scene(name: "plannerMonthDark", view: AnyView(DarkHost { ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerHost(services: services, route: PlannerRoute(mode: .month)) } } }), wait: 6),
            Scene(name: "plannerSheetCall", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, pick: .plan("advising")) } }), wait: 7),
            Scene(name: "plannerChecklist", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, checklist: true) } }), wait: 6),
            Scene(name: "plannerChecklistDark", view: AnyView(DarkHost { ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, checklist: true) } } }), wait: 6),
            Scene(name: "plannerDrawerChecklist", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerDrawerHost(services: services) } }), wait: 5),
            Scene(name: "plannerSheetDark", view: AnyView(DarkHost { ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, pick: .plan("lab")) } } }), wait: 7),
            Scene(name: "somedayArmed", view: AnyView(someday(services, action: .arm)), wait: 8),
            Scene(name: "somedayAsked", view: AnyView(someday(services, action: .ask)), wait: 9),
            Scene(name: "somedaySendFailed", view: AnyView(someday(services, planner: "sendfail", action: .ask)), wait: 4.6),
            Scene(name: "somedayEmpty", view: AnyView(someday(services, planner: "empty")), wait: 6),
            Scene(name: "somedayError", view: AnyView(someday(services, planner: "fail")), wait: 6),
            Scene(name: "somedayLoading", view: AnyView(someday(services, planner: "hang")), wait: 6),
            Scene(name: "somedayOffline", view: AnyView(someday(services, online: false)), wait: 8),
            Scene(name: "somedayStruck", view: AnyView(someday(services, action: .tick)), wait: 5),
            Scene(name: "plannerSomedayDark", view: AnyView(DarkHost { ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerSheetHost(services: services, checklist: true, pick: .someday) } } }), wait: 8),
            Scene(name: "ghar", view: AnyView(ShellHost(services: services, page: .ghar))),
            Scene(name: "gharTag", view: AnyView(ShellHost(services: services, page: .ghar)), wait: 6, steps: [Step(tap: "Ankur's bed lights", shot: "gharTagChosen", wait: 2)]),
            Scene(name: "gharDrawer", view: AnyView(GharHost(store: GharStore(ghar: services.ghar, toaster: Toaster())) { store in DrawerHost { GharDrawer(store: store, filter: .tag("t1"), choose: { _ in }) } })),
            Scene(name: "tag", view: AnyView(GharHost(store: GharStore(ghar: services.ghar, toaster: Toaster())) { TagPage(store: $0, tagId: "t1") })),
            Scene(name: "lightSheet", view: AnyView(GharHost(store: GharStore(ghar: services.ghar, toaster: Toaster())) { LightSheet(store: $0, deviceId: "d1").background(Color.boneRaised) })),
            Scene(name: "chaavi", view: AnyView(ShellHost(services: services, page: .chaavi))),
            Scene(name: "chaaviDrawer", view: AnyView(ChaaviHost(store: ChaaviStore(chaavi: services.chaavi)) { store in DrawerHost { ChaaviDrawer(store: store, choose: { _, _ in }) } })),
            Scene(name: "newLogin", view: AnyView(ChaaviHost(store: ChaaviStore(chaavi: services.chaavi)) { NewItemSheet(store: $0) })),
            Scene(name: "systemDrawer", view: AnyView(SystemDrawerHost(store: SystemStore(nas: services.nas)))),
            Scene(name: "system", view: AnyView(ShellHost(services: services, page: .system))),
            Scene(name: "systemTasks", view: AnyView(ScenarioHost(scenario: "normal") { SystemFocusHost(services: services) }), wait: 7),
            Scene(name: "systemModule", view: AnyView(ScenarioHost(scenario: "normal", nas: "flaky") { ShellHost(services: services, page: .system) }), wait: 6),
            Scene(name: "systemStale", view: AnyView(ScenarioHost(scenario: "normal", nas: "flaky") { ShellHost(services: services, page: .system, online: false) }), wait: 6),
            Scene(name: "systemError", view: AnyView(ScenarioHost(scenario: "normal", nas: "dead") { ShellHost(services: services, page: .system) }), wait: 5),
            Scene(name: "taskMenu", view: AnyView(ScenarioHost(scenario: "normal") { TaskSheetHost(services: services, kind: "browser", status: "working") }), wait: 4, steps: [
                Step(tap: "More", shot: "taskMenuOpen", wait: 1),
                Step(tap: "Pause", shot: "taskMenuPaused", wait: 2.5),
            ]),
            Scene(name: "threadPin", view: AnyView(ScenarioHost(scenario: "normal") { ShellHost(services: services, page: .thread("finance-specialist")) }), wait: 8),
            Scene(name: "agentSheetDark", view: AnyView(AgentSheetHost(services: services).preferredColorScheme(.dark)), wait: 4, steps: [Step(tap: "Stop", shot: "agentStopConfirmDark", wait: 1)]),
            Scene(name: "agentSheetFullDark", view: AnyView(AgentSheetHost(services: services, tall: true).preferredColorScheme(.dark)), wait: 5),
            Scene(name: "agentWakeOpen", view: AnyView(AgentSheetHost(services: services, tall: true)), wait: 5, steps: [Step(tap: "Routine Weekly course review", shot: "agentWakeOpened", wait: 3)]),
            Scene(name: "threadEdges", view: AnyView(ShellHost(services: services, page: .thread("cse-431-specialist"))), wait: 7),
            Scene(name: "threadEdgesDark", view: AnyView(ShellHost(services: services, page: .thread("cse-431-specialist")).preferredColorScheme(.dark)), wait: 7),
            Scene(name: "agentsEdges", view: AnyView(ShellHost(services: services, page: .dadi)), wait: 6),
            Scene(name: "agentsEdgesDark", view: AnyView(ShellHost(services: services, page: .dadi).preferredColorScheme(.dark)), wait: 6),
            Scene(name: "dadiDrawerDark", view: AnyView(AgentsDrawerHost(services: services).preferredColorScheme(.dark))),
            Scene(name: "agentsDrawerCaughtUp", view: AnyView(AgentsDrawerHost(services: services, caughtUp: true)), wait: 4),
            Scene(name: "activityPills", view: AnyView(ActivityPillsHost()), wait: 2),
            Scene(name: "breadcrumbs", view: AnyView(BreadcrumbsHost()), wait: 2),
            Scene(name: "chaaviScoped", view: AnyView(ChaaviScopedHost(services: services)), wait: 4),
            Scene(name: "chaaviItem", view: AnyView(ChaaviItemHost(services: services).background(Color.boneRaised)), wait: 4),
            Scene(name: "fileFolder", view: AnyView(StoreHost(services: services, follow: false) { _, _ in FileViewer(link: BoxLink(path: "/var/home/dadi/Inbox/2026-11", folder: true)) }), wait: 4),
            Scene(name: "reconnectPulse", view: AnyView(ShellHost(services: services, page: .dadi, online: false).reconnecting(.pulse, retry: {})), wait: 4),
            Scene(name: "reconnectLine", view: AnyView(ShellHost(services: services, page: .dadi, online: false).reconnecting(.line, retry: {})), wait: 4),
            Scene(name: "reconnectFailed", view: AnyView(ShellHost(services: services, page: .dadi, online: false).reconnecting(.failure("The node could not start: no route to the control server."), retry: {})), wait: 4),
            Scene(name: "restoreThread", view: AnyView(RestoreHost(services: services)), wait: 3, steps: [
                Step(tap: "", shot: "restoreDuring", wait: 3),
                Step(tap: "", shot: "restoreAfter", wait: 5),
            ]),
            Scene(name: "links", view: AnyView(LinksHost()), wait: 4),
            Scene(name: "linksDark", view: AnyView(LinksHost().preferredColorScheme(.dark)), wait: 4),
            Scene(name: "states", view: AnyView(VStack(spacing: 28) {
                SkeletonRows(count: 3)
                EmptyState(title: "No devices yet", detail: "Add devices from the Ghar page on your Mac or the box.")
            }.padding(20).frame(maxHeight: .infinity, alignment: .top).padding(.top, 80).background(Color.bone))),
        ] + landscape(services)
    }
}
