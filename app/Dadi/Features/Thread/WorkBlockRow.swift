import SwiftUI

/// A finished block of the agent's work between two messages of its thread (or before the first), as Hath groups it, drawn
/// as the status pill it was while it ran (StatusPill), centred: "Worked for 3m · 6 tool calls · 24k tokens" (Hath's active
/// time, gaps left out; tool calls without `yield`; every token its calls moved) or "Failed after 40s" in the late tone. What
/// it thought lives inside it, never at the thread's root. What started it, when Ankur's message did not, is one faint line directly
/// above the pill and never under it: a reminder's title, "Woken by" the agent, or one of Hath's reports (WorkWake). A tap grows
/// the pill out to the sides and down into everything the block did, which came with the page, so it opens at once; its
/// usage is the pill's own line and is not said again inside. The block the live pill carries (the running one, or the one
/// a waiting agent ended with) is not drawn here; when the pill lets it go, the pill is gone and this row is in place in
/// the same frame, still saying the pill's last word and wearing its look, which is rubbed out and the block's own line
/// typed in (Retype), so one pill is seen changing and never two.
/// Under Reduce Motion it lands saying its own line.
struct WorkBlockRow: View {
    let agentId: String
    let block: WorkBlock
    /// True while Ankur has it open; held by the thread by the block's id.
    let open: Bool
    /// Opens or shuts it.
    let toggle: () -> Void
    /// Where its earlier entries stand while they are on a page not read yet; nil once it is whole.
    var earlier: WorkBody.Earlier?

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @ReducedMotion private var reduced
    /// What the pill says while it is being rewritten after landing; nil once it says its own line.
    @State private var rewriting: Retype.Frame?
    /// The live pill this row landed from, as it was when the row first appeared; nil for a block that was already in the thread.
    @State private var landing: PillLanding?

    /// - Parameter landing: the live pill that just let this block go, when it did.
    init(agentId: String, block: WorkBlock, open: Bool, toggle: @escaping () -> Void, earlier: WorkBody.Earlier? = nil, landing: PillLanding? = nil) {
        (self.agentId, self.block, self.open, self.toggle, self.earlier) = (agentId, block, open, toggle, earlier)
        _landing = State(initialValue: landing)
        _rewriting = State(initialValue: landing.map { Retype.Frame(text: $0.word, after: .zero, erasing: true) })
    }

    var body: some View {
        let wake = earlier == nil ? WorkWake.of(block, in: threads.history[agentId]) : nil
        let lead = WorkFormat.worked(block), facts = WorkFormat.facts(block)
        let typed = reduced ? nil : rewriting
        VStack(spacing: Spacing.x1) {
            if let wake {
                let name = { (id: String) in agents.agents[id]?.name ?? id }
                Text(wake.header(name: name)).font(.caption).foregroundStyle(wake.isFailure ? WorkFormat.failureTint : .inkFaint).lineLimit(1)
                    .accessibilityLabel(wake.spoken(name: name))
            }
            StatusPill(kind: typed?.erasing == true ? landing?.kind ?? .worked : block.failed ? .failed : .worked,
                       label: typed.map { $0.erasing ? $0.text : String($0.text.prefix(lead.count)) } ?? lead,
                       quiet: typed.map { $0.erasing ? "" : String($0.text.dropFirst(lead.count)) } ?? facts,
                       spoken: WorkFormat.spoken(block), open: open, toggle: toggle, identifier: "thread-work") {
                WorkBody(block: block, agentId: agentId, earlier: earlier).equatable()
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.top, ThreadSpacing.gap)
        .task {
            guard let landing, rewriting != nil else { return }
            for frame in Retype.frames(from: landing.word, to: lead + facts) {
                do { try await Task.sleep(for: frame.after) } catch { break }
                rewriting = frame
            }
            rewriting = nil
        }
    }
}

/// PillLanding is the live pill letting its block go into the thread: what the pill said and was as it went, which the
/// block's pill rewrites into its own line.
struct PillLanding: Equatable {
    /// The pill's word: "working" or "waiting".
    let word: String
    let kind: StatusPillKind
}
