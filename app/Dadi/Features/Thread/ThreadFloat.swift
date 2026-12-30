import SwiftUI

/// ThreadFloat is the live status pill, floating centred just above a thread's composer or dock. It is an overlay on the
/// messages, not part of the bottom bar, so it appearing or leaving never changes the bar's height.
///
/// The live pill (StatusPill) is one pill for working and waiting: it says `working` with the three dots flowing while the
/// agent works (or while the thread still holds its running block) and `waiting` with the dots parked while it watches,
/// the dots gliding between the two and the word fading in place (220 ms); nothing at rest. It rises in over 280 ms. What
/// woke the block it carries is one faint line directly above it, the same line that sits above the block in the thread
/// (WorkWake). A tap brings its card, 8 pt above it, the capsule staying as it was: a pinned top that says what Hath says the
/// agent is doing now, what it waits on and for how long (LiveStatus) and lists its browsers and terminals (ToolList), and
/// under it, scrolling, everything the agent thought and did in the block the pill carries, live, thoughts inline between
/// the calls, following its newest line unless the reader scrolled up. It opens before any block exists, onto the top
/// alone. The browsers and terminals the agent holds are also small icons on the pill's face (ToolStack); they are read
/// from Nas when the thread opens and on each of its task changes while the app is forward. A waiting agent keeps the
/// block it ended with in the pill. When the agent rests, or something newer follows the block, the pill is gone and the
/// block is in the thread in the same frame, still saying the pill's word, which it rewrites into its own line
/// (WorkBlockRow): never two pills. A pill that carried nothing fades.
struct ThreadFloat: View {
    let agentId: String
    /// What Hath says the agent is doing.
    let presence: Presence
    /// The block the pill carries (ThreadHistory.carried).
    let carried: WorkBlock?
    /// What woke that block, when the owner's message did not.
    let wake: WorkWake?
    /// The pill is open.
    @Binding var open: Bool
    /// True while the pill carries a block that will land in the thread when it goes: it then goes at once, without a fade.
    let lands: Bool
    /// The tallest the open card's body grows before it scrolls.
    let limit: CGFloat

    @Environment(AgentsStore.self) private var agents
    @Environment(SystemStore.self) private var system
    @Environment(\.scenePhase) private var scenePhase
    @ReducedMotion private var reduced
    /// The agent's browsers and terminals, most recently active first.
    @State private var tools: [AgentTool] = []
    /// Why they could not be read, when they could not.
    @State private var toolsProblem: String?
    /// When the tools are read again: on each of Nas's task changes, and on the app coming forward.
    private struct Reload: Hashable {
        let changes: Int
        let forward: Bool
    }
    private var kind: StatusPillKind? { Self.kind(state: presence.state, running: carried?.running == true) }

    /// What the live pill says, or nil when there is no pill: `waiting` while the agent watches, `working` while it works
    /// or the thread still holds its running block.
    static func kind(state: AgentState, running: Bool) -> StatusPillKind? {
        switch state {
        case .waiting: .waiting
        case .working: .working
        case .idle: running ? .working : nil
        }
    }

    /// The live pill's word for `kind`.
    static func word(_ kind: StatusPillKind) -> String { kind == .waiting ? "waiting" : "working" }

    /// The room the float takes above the thread's foot, which the thread's end keeps clear: the pill and, with a cause, its line.
    static func height(_ kind: StatusPillKind?, cause: Bool) -> CGFloat {
        kind == nil ? 0 : StatusPillKind.height + Spacing.x2 + (cause ? causeHeight : 0)
    }

    /// The cause line's height with its gap to the pill, at the default text size.
    private static let causeHeight: CGFloat = 20

    var body: some View {
        VStack(spacing: Spacing.x1) {
            if let kind {
                if let wake, carried != nil {
                    let name = { (id: String) in agents.agents[id]?.name ?? id }
                    Text(wake.header(name: name)).font(.caption).foregroundStyle(wake.isFailure ? WorkFormat.failureTint : .inkFaint).lineLimit(1)
                        .accessibilityLabel(wake.spoken(name: name))
                        .transition(.opacity)
                }
                pill(kind)
                    .transition(.asymmetric(insertion: AnyTransition(Drift(offset: 6)), removal: .opacity))
            }
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
        .dadiAnimation(kind == nil && lands ? nil : Motion.eased(kind == nil ? 0.18 : 0.28), value: kind == nil)
        .dadiAnimation(Motion.eased(0.22), value: kind)
        .task(id: Reload(changes: system.changes, forward: scenePhase == .active)) { await loadTools() }
    }

    private func loadTools() async {
        guard scenePhase == .active else { return }
        do {
            tools = AgentTool.of(try await system.fetchTasks(), agent: agentId)
            toolsProblem = nil
        } catch is CancellationError {
            return
        } catch {
            toolsProblem = error.localizedDescription
        }
    }

    private func pill(_ kind: StatusPillKind) -> some View {
        let word = Self.word(kind)
        let top = VStack(spacing: Spacing.x3) {
            LiveStatus(presence: presence) { agents.agents[$0]?.name ?? $0 }
            if !tools.isEmpty || toolsProblem != nil {
                ToolList(tools: tools, owner: agents.agents[agentId]?.name ?? agentId, problem: toolsProblem) { await loadTools() }
            }
        }
        return StatusPill(kind: kind, label: word, spoken: tools.isEmpty ? nil : "\(word), \(AgentTool.spoken(tools))", open: open, grow: .up, limit: limit,
                          holding: ["working", "waiting"], marks: tools.isEmpty ? nil : AnyView(ToolStack(tools: tools)),
                          summary: AnyView(top), bodied: carried != nil, toggle: { open.toggle() }, identifier: "status-pill") {
            if let carried {
                WorkBody(block: carried, agentId: agentId, live: true, thought: presence.state == .working ? agents.thoughts[agentId] : nil).equatable()
                    .accessibilityLabel("What the agent is doing now")
            }
        }
    }
}
