import SwiftUI

/// What lies in the drawer for the page that is open: each tab's own drawer, closing the drawer when a choice is made and
/// ignoring a tap that is the end of a sideways swipe.
struct HomeDrawerContent: View {
    let tab: HomeView.Tab
    @Binding var planner: PlannerRoute
    @Binding var gharFilter: GharPage.Filter
    @Binding var agentsFilter: AgentGroups.Filter
    @Binding var systemFocus: SystemPage.Section?
    let online: Bool
    /// True while a sideways drag is moving the drawer and just after, so the row a swipe ends on is not taken as a tap.
    let swiping: Bool
    let close: () -> Void
    /// Opens an agent's thread, in place of the thread open.
    let openThread: (String) -> Void
    /// Opens an agent's sheet.
    let details: (String) -> Void
    /// Opens the Agents list.
    let showAgents: () -> Void
    /// Opens the thread of an agent a Planner item belongs to, with Ankur's RSVP ready in its composer when given.
    let message: (String, String?) -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(PlannerStore.self) private var plannerStore
    @Environment(GharStore.self) private var ghar
    @Environment(ChaaviStore.self) private var chaavi
    @Environment(SystemStore.self) private var system

    var body: some View {
        switch tab {
        case .ghar:
            GharDrawer(store: ghar, filter: gharFilter) { next in
                guard !swiping else { return }
                withAnimation(Motion.snap) { gharFilter = next }
                close()
            }
        case .chaavi:
            ChaaviDrawer(store: chaavi) { kind, scope in
                guard !swiping else { return }
                withAnimation(Motion.settle) {
                    chaavi.kind = kind
                    chaavi.scope = scope
                }
                close()
            }
        case .system:
            SystemDrawer(store: system) { section in
                guard !swiping else { return }
                systemFocus = section
                close()
            }
        case .planner:
            PlannerDrawer(store: plannerStore, route: planner, online: online, message: message, reachable: agents.isActive, nameOf: threads.name(of:)) { next in
                guard !swiping else { return }
                withAnimation(Motion.settle) { planner = next }
                close()
            }
        case .dadi:
            AgentsDrawerContent(filter: agentsFilter) { agentId in
                guard !swiping else { return }
                close()
                openThread(agentId)
            } details: { agentId in
                close()
                details(agentId)
            } choose: { next in
                guard !swiping else { return }
                withAnimation(Motion.snap) { agentsFilter = next }
                showAgents()
                close()
            }
        }
    }
}
