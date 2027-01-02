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
    /// Something done to the window in place of a tap or typing (a scroll, giving up the keyboard).
    var act: (@MainActor (UIWindow) -> Void)?
}

enum Scenes {
    /// `count` frames of a scene in motion, a tenth of a second apart (and the time each takes to draw), named `name` and a number.
    static func frames(_ name: String, _ count: Int) -> [Step] {
        (1...count).map { Step(tap: "", shot: "\(name)\($0 < 10 ? "0" : "")\($0)", wait: 0.1) }
    }

    /// The Someday sheet over the checklist, with `planner` as the fixture mode.
    @MainActor
    static func someday(_ services: Services, planner: String = "busy", online: Bool = true, action: SomedayAction = .none) -> some View {
        ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: planner) { SomedayHost(services: services, online: online, action: action) } }
    }

    /// A thread taken through the states its end must hold in: the keyboard up, the keyboard down again, scrolled to its top
    /// and back to its end, a shot at each.
    @MainActor
    static func threadEndSteps(_ name: String) -> [Step] {
        [
            Step(tap: "", typing: "Check the quiz date", shot: "\(name)Keyboard", wait: 2.5),
            Step(tap: "", shot: "\(name)KeyboardDown", wait: 2.5, act: { $0.endEditing(true) }),
            Step(tap: "", shot: "\(name)Top", wait: 2, act: { Drive.scrollThread($0, toEnd: false) }),
            Step(tap: "", shot: "\(name)Back", wait: 2.5, act: { Drive.scrollThread($0, toEnd: true) }),
        ]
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
            Scene(name: "threadRouting", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist"), routing: true)), wait: 8),
            Scene(name: "taskSheetBrowser", view: AnyView(ScenarioHost(scenario: "normal") { TaskSheetHost(services: services, kind: "browser", status: "paused") })),
            Scene(name: "taskSheetTerminal", view: AnyView(ScenarioHost(scenario: "normal") { TaskSheetHost(services: services, kind: "terminal", status: "working") })),
            Scene(name: "systemAsking", view: AnyView(ScenarioHost(scenario: "asking") { ShellHost(services: services, page: .system) })),
            Scene(name: "agentSheet", view: AnyView(AgentSheetHost(services: services)), wait: 4),
            Scene(name: "agentSheetFull", view: AnyView(AgentSheetHost(services: services, tall: true)), wait: 5),
            Scene(name: "agentsOffline", view: AnyView(ComposeHost(services: services, online: false))),
            Scene(name: "threadPreloaded", view: AnyView(PreloadedThreadHost(services: services, agentId: "films-project-manager")), wait: 8),
            Scene(name: "composerForms", view: AnyView(ComposerFormsHost()), wait: 3),
            Scene(name: "threadComposing", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist"))), wait: 7, steps: [Step(tap: "", typing: "Can you check the quiz date again before Thursday?", shot: "threadComposingOpen", wait: 2)]),
            Scene(name: "threadMenu", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist"))), wait: 7, steps: [Step(tap: "Thread menu", shot: "threadMenuOpen", wait: 1.5)]),
            Scene(name: "threadSearch", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist"))), wait: 7, steps: [Step(tap: "Thread menu", shot: "threadSearchMenu", wait: 1), Step(tap: "Search in thread", shot: "threadSearchOpen", wait: 1.5), Step(tap: "", typing: "quiz", shot: "threadSearchTyped", wait: 1.5)]),
            Scene(name: "thread", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist")))),
            Scene(name: "threadPillLast", view: AnyView(ScenarioHost(scenario: "normal", hath: "idle") { ShellHost(services: services, page: .thread("cs-101-specialist")) }), wait: 7, steps: threadEndSteps("threadPillLast")),
            Scene(name: "threadPillLastLong", view: AnyView(ScenarioHost(scenario: "normal", hath: "longdone") { ShellHost(services: services, page: .thread("cs-101-specialist")) }), wait: 7, steps: threadEndSteps("threadPillLastLong")),
            Scene(name: "threadPillLastDark", view: AnyView(ScenarioHost(scenario: "normal", hath: "longdone") { ShellHost(services: services, page: .thread("cs-101-specialist")).preferredColorScheme(.dark) }), wait: 7),
            Scene(name: "threadEmpty", view: AnyView(ScenarioHost(scenario: "normal", hath: "empty") { ShellHost(services: services, page: .thread("cs-101-specialist")) }), wait: 7),
            Scene(name: "threadEmptyWorking", view: AnyView(ScenarioHost(scenario: "normal", hath: "emptyworking") { ShellHost(services: services, page: .thread("cs-101-specialist")) }), wait: 7),
            Scene(name: "threadEmptyWorkingDark", view: AnyView(ScenarioHost(scenario: "normal", hath: "emptyworking") { ShellHost(services: services, page: .thread("cs-101-specialist")).preferredColorScheme(.dark) }), wait: 7),
            Scene(name: "somedayAsked", view: AnyView(someday(services, action: .ask)), wait: 9),
            Scene(name: "somedaySendFailed", view: AnyView(someday(services, planner: "sendfail", action: .ask)), wait: 4.6),
            Scene(name: "somedayEmpty", view: AnyView(someday(services, planner: "empty")), wait: 6),
            Scene(name: "somedayError", view: AnyView(someday(services, planner: "fail")), wait: 6),
            Scene(name: "somedayLoading", view: AnyView(someday(services, planner: "hang")), wait: 6),
            Scene(name: "somedayOffline", view: AnyView(someday(services, online: false)), wait: 8),
            Scene(name: "somedayStruck", view: AnyView(someday(services, action: .tick)), wait: 5),
            Scene(name: "chaavi", view: AnyView(ShellHost(services: services, page: .chaavi))),
            Scene(name: "chaaviTypes", view: AnyView(ChaaviTypesHost(services: services)), wait: 4),
            Scene(name: "chaaviTypesDark", view: AnyView(DarkHost { ChaaviTypesHost(services: services) }), wait: 4),
            Scene(name: "chaaviTypesXXL", view: AnyView(ChaaviTypesHost(services: services).dynamicTypeSize(.accessibility2)), wait: 7),
            Scene(name: "newLogin", view: AnyView(ChaaviHost(store: ChaaviStore(chaavi: services.chaavi)) { NewItemSheet(store: $0) })),
            Scene(name: "system", view: AnyView(ShellHost(services: services, page: .system).environment(Connection(showing: .connected)))),
            Scene(name: "systemDark", view: AnyView(ShellHost(services: services, page: .system).environment(Connection(showing: .connected)).preferredColorScheme(.dark))),
            Scene(name: "systemTasks", view: AnyView(ScenarioHost(scenario: "normal") { SystemFocusHost(services: services) }), wait: 7),
            Scene(name: "systemModule", view: AnyView(ScenarioHost(scenario: "normal", nas: "flaky") { ShellHost(services: services, page: .system) }), wait: 6),
            Scene(name: "systemStale", view: AnyView(ScenarioHost(scenario: "normal", nas: "flaky") { ShellHost(services: services, page: .system, online: false) }), wait: 6),
            Scene(name: "systemQuiet", view: AnyView(ScenarioHost(scenario: "normal", nas: "quiet") { SystemFocusHost(services: services, to: .drives) }), wait: 7),
            Scene(name: "pressedSystemRows", view: AnyView(ScenarioHost(scenario: "normal") { SystemFocusHost(services: services, to: .devices) }.environment(\.holdCardShown, true)), wait: 7),
            Scene(name: "browserSection", view: AnyView(ScenarioHost(scenario: "normal") { WebSectionHost(services: services) }), wait: 5),
            Scene(name: "browserSectionDark", view: AnyView(ScenarioHost(scenario: "normal") { WebSectionHost(services: services) }.preferredColorScheme(.dark)), wait: 5),
            Scene(name: "browserLoading", view: AnyView(ScenarioHost(scenario: "normal", nas: "hang") { WebSectionHost(services: services) }), wait: 3),
            Scene(name: "browserEmpty", view: AnyView(ScenarioHost(scenario: "normal", nas: "quiet") { WebSectionHost(services: services) }), wait: 5),
            Scene(name: "browserError", view: AnyView(ScenarioHost(scenario: "normal", nas: "dead") { WebSectionHost(services: services) }), wait: 5),
            Scene(name: "browserOffline", view: AnyView(ScenarioHost(scenario: "normal", nas: "stale") { WebSectionHost(services: services, online: false) }), wait: 6),
            Scene(name: "browserPopover", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services) }), wait: 4),
            Scene(name: "browserPopoverDark", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services) }.preferredColorScheme(.dark)), wait: 4),
            Scene(name: "browserPopoverEmpty", view: AnyView(ScenarioHost(scenario: "normal", nas: "quiet") { WebAreaHost(services: services) }), wait: 4),
            Scene(name: "browserPopoverLoading", view: AnyView(ScenarioHost(scenario: "normal", nas: "hang") { WebAreaHost(services: services) }), wait: 3),
            Scene(name: "browserPopoverError", view: AnyView(ScenarioHost(scenario: "normal", nas: "dead") { WebAreaHost(services: services) }), wait: 4),
            Scene(name: "browserPopoverOffline", view: AnyView(ScenarioHost(scenario: "normal", nas: "stale") { WebAreaHost(services: services, online: false) }), wait: 6),
            Scene(name: "browserAgents", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, area: .agents) }), wait: 4),
            Scene(name: "browserTabStrip", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-3") }), wait: 4),
            Scene(name: "browserTabStripDark", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-3") }.preferredColorScheme(.dark)), wait: 4),
            Scene(name: "browserComposed", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-desk") }), wait: 4),
            Scene(name: "browserComposedDark", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-desk") }.preferredColorScheme(.dark)), wait: 4),
            Scene(name: "browserPane", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-desk-docs") }), wait: 4),
            Scene(name: "browserPaneFile", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-desk-file") }), wait: 5),
            Scene(name: "browserBlank", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-8") }), wait: 4),
            Scene(name: "browserBlankDark", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, opening: "t-8") }.preferredColorScheme(.dark)), wait: 4),
            Scene(name: "browserBlankEmpty", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, area: .workspace("w-2"), opening: "t-7") }), wait: 4),
            Scene(name: "browserNaming", view: AnyView(ScenarioHost(scenario: "normal") { WebSectionHost(services: services) }), wait: 5,
                  steps: [Step(tap: "New workspace", shot: "browserNamingOpen"), Step(tap: "", typing: "Chemistry", shot: "browserNamingTyped")]),
            Scene(name: "browserNamingDark", view: AnyView(ScenarioHost(scenario: "normal") { WebSectionHost(services: services) }.preferredColorScheme(.dark)), wait: 5,
                  steps: [Step(tap: "New workspace", shot: "browserNamingDarkOpen"), Step(tap: "", typing: "Chemistry", shot: "browserNamingDarkTyped")]),
            Scene(name: "browserNamingStill", view: AnyView(ScenarioHost(scenario: "normal") { WebSectionHost(services: services) }.environment(\.holdsStill, true)), wait: 5,
                  steps: [Step(tap: "New workspace", shot: "browserNamingStillOpen")]),
            Scene(name: "browserNotice", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, notice: WebNotice(message: "Pinned tab updated to piazza.com/class/abc", action: nil)) }), wait: 5),
            Scene(name: "browserNoticeDark", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, notice: WebNotice(message: "Deleted Hacker News", action: nil)) }.preferredColorScheme(.dark)), wait: 5),
            Scene(name: "browserNoticeStill", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, notice: WebNotice(message: "Reconnecting. Your changes are kept.", action: nil)) }.environment(\.holdsStill, true)), wait: 5),
            Scene(name: "healthLight", view: AnyView(HealthLitHost { ShellHost(services: services, page: .system).environment(Connection(showing: .connected)) }), wait: 6),
            Scene(name: "healthSheet", view: AnyView(HealthLitHost { Color.clear.sheet(isPresented: .constant(true)) { HealthSheet() } }), wait: 5),
            Scene(name: "healthThread", view: AnyView(HealthLitHost { ShellHost(services: services, page: .thread("cs-101-specialist")).environment(Connection(showing: .connected)) }), wait: 7),
            Scene(name: "browserNoticeRetry", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, notice: WebNotice(message: "Couldn't delete the tab", action: .retry)) }), wait: 5),
            Scene(name: "browserIcons", view: AnyView(WebIconsHost()), wait: 2),
            Scene(name: "browserIconsDark", view: AnyView(WebIconsHost().preferredColorScheme(.dark)), wait: 2),
            Scene(name: "browserAgentTab", view: AnyView(ScenarioHost(scenario: "normal") { WebAreaHost(services: services, area: .agents, opening: "t-6") }), wait: 5),
            Scene(name: "browserShell", view: AnyView(ScenarioHost(scenario: "normal") { ShellHost(services: services, page: .system) }.environment(Connection(showing: .connected))), wait: 6, steps: [
                Step(tap: "Personal", shot: "browserShellPopover", wait: 2.5),
            ]),
            Scene(name: "systemError", view: AnyView(ScenarioHost(scenario: "normal", nas: "dead") { ShellHost(services: services, page: .system) }), wait: 5),
            Scene(name: "taskMenu", view: AnyView(ScenarioHost(scenario: "normal") { TaskSheetHost(services: services, kind: "browser", status: "working") }), wait: 4, steps: [
                Step(tap: "More", shot: "taskMenuOpen", wait: 1),
                Step(tap: "Pause", shot: "taskMenuPaused", wait: 2.5),
            ]),
            Scene(name: "threadPin", view: AnyView(ScenarioHost(scenario: "normal") { ShellHost(services: services, page: .thread("finance-specialist")) }), wait: 8),
            Scene(name: "agentSheetDark", view: AnyView(AgentSheetHost(services: services).preferredColorScheme(.dark)), wait: 4),
            Scene(name: "agentSheetFullDark", view: AnyView(AgentSheetHost(services: services, tall: true).preferredColorScheme(.dark)), wait: 5),
            Scene(name: "threadWorkOpen", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist"))), wait: 7, steps: [Step(tap: "Worked for 30 seconds, 3 tool calls, 72 thousand tokens", shot: "threadWorkOpened", wait: 3)]),
            Scene(name: "threadWoken", view: AnyView(ScenarioHost(scenario: "normal", hath: "woken") { ShellHost(services: services, page: .thread("cs-101-specialist")) }), wait: 7),
            Scene(name: "threadWokenDark", view: AnyView(ScenarioHost(scenario: "normal", hath: "woken") { ShellHost(services: services, page: .thread("cs-101-specialist")).preferredColorScheme(.dark) }), wait: 7),
            Scene(name: "workBlocksOpen", view: AnyView(WorkBlocksOpenHost(services: services)), wait: 3),
            Scene(name: "workBlocksOpenXXL", view: AnyView(WorkBlocksOpenHost(services: services).dynamicTypeSize(.accessibility2)), wait: 3),
            Scene(name: "pillWaits", view: AnyView(PillPhasesHost(services: services, phases: [(4, "waiting")])), wait: 3.7, steps: frames("pillWaits", 12)),
            Scene(name: "pillWorksAgain", view: AnyView(PillPhasesHost(services: services, start: "waiting", phases: [(4, "working")])), wait: 3.7, steps: frames("pillWorksAgain", 12)),
            Scene(name: "pillWaitingLands", view: AnyView(PillPhasesHost(services: services, start: "waiting", phases: [(4, "idle")])), wait: 4.5, steps: frames("pillWaitingLands", 18)),
            Scene(name: "pillWaitingLandsDark", view: AnyView(PillPhasesHost(services: services, start: "waiting", phases: [(4, "idle")]).preferredColorScheme(.dark)), wait: 4.5, steps: frames("pillWaitingLandsDark", 18)),
            Scene(name: "pillWoken", view: AnyView(PillPhasesHost(services: services, start: "idle", phases: [(4, "working")])), wait: 3.7, steps: frames("pillWoken", 12)),
            Scene(name: "pillLanding", view: AnyView(PillPhasesHost(services: services)), wait: 4.5, steps: frames("pillLanding", 18)),
            Scene(name: "threadEdges", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist"))), wait: 7),
            Scene(name: "threadEdgesDark", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist")).preferredColorScheme(.dark)), wait: 7),
            Scene(name: "agentsOpen", view: AnyView(ShellHost(services: services, page: .dadi)), wait: 6, steps: [Step(tap: "finance-specialist", shot: "agentsOpened", wait: 3)]),
            Scene(name: "agentsWorking", view: AnyView(ScenarioHost(scenario: "normal", hath: "working") { ShellHost(services: services, page: .dadi) }), wait: 6),
            Scene(name: "agentsWaiting", view: AnyView(ScenarioHost(scenario: "normal", hath: "waiting") { ShellHost(services: services, page: .dadi) }), wait: 6),
            Scene(name: "agentsWaitingDark", view: AnyView(ScenarioHost(scenario: "normal", hath: "waiting") { ShellHost(services: services, page: .dadi).preferredColorScheme(.dark) }), wait: 6),
            Scene(name: "agentsEdges", view: AnyView(ShellHost(services: services, page: .dadi)), wait: 6),
            Scene(name: "agentsEdgesDark", view: AnyView(ShellHost(services: services, page: .dadi).preferredColorScheme(.dark)), wait: 6),
            Scene(name: "threadXXL", view: AnyView(ShellHost(services: services, page: .thread("cs-101-specialist")).dynamicTypeSize(.accessibility2)), wait: 7),
            Scene(name: "agentSheetXXL", view: AnyView(AgentSheetHost(services: services).dynamicTypeSize(.accessibility2)), wait: 5),
            Scene(name: "activityPills", view: AnyView(ActivityPillsHost()), wait: 2, steps: [Step(tap: "", shot: "activityPillsB", wait: 0.35), Step(tap: "", shot: "activityPillsC", wait: 0.35)]),
            Scene(name: "activityPillsXXL", view: AnyView(ActivityPillsHost(size: .accessibility3)), wait: 2),
            Scene(name: "activityPillsXL", view: AnyView(ActivityPillsHost(size: .xxxLarge)), wait: 2),
            Scene(name: "activityPillsNarrow", view: AnyView(ActivityPillsHost(width: 260)), wait: 2),
            Scene(name: "activityPillsDark", view: AnyView(ActivityPillsHost().preferredColorScheme(.dark)), wait: 2),
            Scene(name: "breadcrumbs", view: AnyView(BreadcrumbsHost()), wait: 2),
            Scene(name: "chaaviScoped", view: AnyView(ChaaviScopedHost(services: services)), wait: 4),
            Scene(name: "agentPopover", view: AnyView(StoreHost(services: services) { stores in
                PresentedHost { AgentSheet(agentId: "cs-101-specialist", selectAgent: { _ in }, openThread: { _ in }).task { await stores.agents.refresh() } }
            }), wait: 5),
            Scene(name: "chaaviItemPopover", view: AnyView(PresentedHost { ChaaviItemHost(services: services) }), wait: 5),
            Scene(name: "chaaviItem", view: AnyView(ChaaviItemHost(services: services).background(Color.boneRaised)), wait: 4),
            Scene(name: "fileFolder", view: AnyView(StoreHost(services: services, follow: false) { _ in FileViewer(link: FileLink(path: "/var/home/ankur/Inbox/2026-11", folder: true)) }), wait: 4),
            // Every hold surface with its touch-down card held up, so the held shape is seen to be the row's or card's own.
            Scene(name: "pressedAgents", view: AnyView(ShellHost(services: services, page: .dadi).environment(\.holdCardShown, true)), wait: 6),
            Scene(name: "pressedSystem", view: AnyView(ShellHost(services: services, page: .system).environment(Connection(showing: .connected)).environment(\.holdCardShown, true)), wait: 6),
            Scene(name: "pressedSystemDark", view: AnyView(ShellHost(services: services, page: .system).environment(Connection(showing: .connected)).environment(\.holdCardShown, true).preferredColorScheme(.dark)), wait: 6),
            Scene(name: "pressedFiles", view: AnyView(StoreHost(services: services, follow: false) { _ in FileViewer(link: FileLink(path: "/var/home/ankur/Inbox/2026-11", folder: true)) }.environment(\.holdCardShown, true)), wait: 4),
            Scene(name: "pressedThread", view: AnyView(ScenarioHost(scenario: "normal") { ShellHost(services: services, page: .thread("finance-specialist")) }.environment(\.holdCardShown, true)), wait: 8),
            Scene(name: "pressedWork", view: AnyView(WorkBlocksOpenHost(services: services).environment(\.holdCardShown, true)), wait: 3),
            Scene(name: "pressedPlanner", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal", planner: "allday") { PlannerHost(services: services) } }.environment(\.holdCardShown, true)), wait: 7),
            Scene(name: "pressedPlannerDue", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerHost(services: services, open: .due) } }.environment(\.holdCardShown, true)), wait: 8),
            Scene(name: "pressedPlanSheet", view: AnyView(ClockHost(hour: 13) { ScenarioHost(scenario: "normal") { PlannerHost(services: services, open: .plan("advising")) } }.environment(\.holdCardShown, true)), wait: 7),
            Scene(name: "reconnectPulse", view: AnyView(ShellHost(services: services, page: .dadi, online: false).reconnecting(.pulse, reconnect: {})), wait: 4),
            Scene(name: "reconnectLine", view: AnyView(ShellHost(services: services, page: .dadi, online: false).reconnecting(.line, reconnect: {})), wait: 4),
            Scene(name: "connectingChecking", view: AnyView(MarkHost(state: .checking)), wait: 1),
            Scene(name: "connectingDisconnected", view: AnyView(MarkHost(state: .disconnected)), wait: 3),
            Scene(name: "connectingFailed", view: AnyView(MarkHost(state: .failed)), wait: 3),
            Scene(name: "connectingOff", view: AnyView(MarkHost(state: .off)), wait: 3),
            Scene(name: "connectingOffDark", view: AnyView(MarkHost(state: .off).preferredColorScheme(.dark)), wait: 3),
            Scene(name: "powerButtons", view: AnyView(PowerButtonsHost()), wait: 1),
            Scene(name: "powerButtonsDark", view: AnyView(PowerButtonsHost().preferredColorScheme(.dark)), wait: 1),
            Scene(name: "restoreThread", view: AnyView(RestoreHost(services: services)), wait: 3, steps: [
                Step(tap: "", shot: "restoreDuring", wait: 3),
                Step(tap: "", shot: "restoreAfter", wait: 5),
            ]),
            Scene(name: "links", view: AnyView(LinksHost()), wait: 4),
            Scene(name: "linksDark", view: AnyView(LinksHost().preferredColorScheme(.dark)), wait: 4),
            Scene(name: "states", view: AnyView(VStack(spacing: 28) {
                SkeletonRows(count: 3)
                ContentUnavailableView("No devices yet", systemImage: "lightbulb", description: Text("Add devices from the Ghar page on your Mac or the box."))
            }.padding(20).frame(maxHeight: .infinity, alignment: .top).padding(.top, 80).background(Color.bone))),
        ] + agents(services) + landscape(services) + planner(services) + ghar(services) + chaavi(services)
    }
}

/// `content` with two warnings lit for as long as it shows.
private struct HealthLitHost<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .task {
                // After the scene before this one has gone, so its reset does not put these out.
                try? await Task.sleep(for: .seconds(1))
                Health.shared.set(.init(key: "stream:Hath", symbol: "bolt.horizontal", label: "Hath not live", detail: "The connection timed out. Trying again."))
                Health.shared.set(.init(key: "notifications", symbol: "bell.slash", label: "Notifications off", detail: "Turn them on in Settings to hear from your agents."))
            }
            .onDisappear { Health.shared.reset() }
    }
}
