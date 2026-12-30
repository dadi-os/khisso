import SwiftUI

/// A finished block of the agent's work between two messages of its thread (or before the first), as Hath groups it, drawn
/// as the status pill it was while it ran (StatusPill), centred: "Worked for 3m · 6 tool calls · 24k tokens" (Hath's active
/// time, gaps left out; tool calls without `yield`; every token its calls moved) or "Failed after 40s" in the late tone. What
/// it thought lives inside it, never at the thread's root. What started it, when the owner's message did not, is one faint line directly
/// above the pill and never under it: a reminder's title, "Woken by" the agent, or one of Hath's reports (WorkWake). A tap opens
/// the pill as its own card, the column wide, and unfolds everything the block did under its face (StatusPill), thoughts inline
/// between the calls; it came with the page, so it opens at once; its usage is the pill's own line and is not said again inside. The block the live pill carries (the running one, or the one
/// a waiting agent ended with) is not drawn here; when the pill lets it go, the pill is gone and this row is in place in
/// the same frame, still saying the pill's last word and wearing its look, which is rubbed out and the block's own line
/// typed in (Retype), so one pill is seen changing and never two. It takes its room in the thread at once and only fades
/// and rises 6 pt into it over 240 ms.
/// Under Reduce Motion it lands saying its own line.
struct WorkBlockRow: View {
    let agentId: String
    let block: WorkBlock
    /// The tallest its open body grows before it scrolls.
    var limit: CGFloat = 480
    /// The height the thread shows between its title and whatever stands below its last row. An open block is never
    /// taller, so one opened at the thread's end, which the scroll view keeps in view as it grows, stops with its header
    /// just under the title (Thaali's rule, thread/scroll.ts).
    var room: CGFloat = .infinity
    /// For a block with rows after it: runs its opening once the thread no longer follows its end.
    var hold: ((@escaping () -> Void) -> Void)?
    /// Where its earlier entries stand while they are on a page not read yet; nil once it is whole.
    var earlier: WorkBody.Earlier?

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @ReducedMotion private var reduced
    /// The least an open body shows, when large type and the keyboard leave the thread less room than that.
    static let least: CGFloat = 120

    /// The row's height shut, noted when it is laid out and read only as the block opens.
    @State private var shut = Shut()

    /// Outside the view's state, so noting it redraws nothing.
    private final class Shut {
        var height: CGFloat = 0
    }

    /// True while the owner has it open: a block opens only when he opens it.
    @State private var open: Bool
    /// What the pill says while it is being rewritten after landing; nil once it says its own line.
    @State private var rewriting: Retype.Frame?
    /// The live pill this row landed from, as it was when the row first appeared; nil for a block that was already in the thread.
    @State private var landing: PillLanding?
    /// False until a landing row has started to fade and rise into its place (240 ms); its room is taken at once.
    @State private var landed: Bool

    /// - Parameters:
    ///   - open: whether it starts open.
    ///   - landing: the live pill that just let this block go, when it did.
    ///   - hold: for a block with rows after it, runs its opening once the thread no longer follows its end.
    init(agentId: String, block: WorkBlock, open: Bool = false, limit: CGFloat = 480, earlier: WorkBody.Earlier? = nil, room: CGFloat = .infinity, landing: PillLanding? = nil,
         hold: ((@escaping () -> Void) -> Void)? = nil) {
        (self.agentId, self.block, self.limit, self.earlier, self.room, self.hold) = (agentId, block, limit, earlier, room, hold)
        _open = State(initialValue: open)
        _landing = State(initialValue: landing)
        _landed = State(initialValue: landing == nil)
        _rewriting = State(initialValue: landing.map { Retype.Frame(text: $0.word, after: .zero, erasing: true) })
    }

    /// Opens or shuts the block; one with rows after it opens through `hold`, so its pressed header keeps its line.
    private func toggle() {
        if let hold, !open { hold { open = true } } else { open.toggle() }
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
                       spoken: WorkFormat.spoken(block), open: open, limit: max(Self.least, min(limit, room - shut.height - 1)), toggle: toggle, identifier: "thread-work") {
                WorkBody(block: block, agentId: agentId, earlier: earlier).equatable()
            }
            .frame(maxWidth: .infinity)
        }
        // Only the fade and the rise animate: the row's own room is taken in the update it appears in.
        .animation(Motion.arrive) { $0.opacity(landed || reduced ? 1 : 0).offset(y: landed || reduced ? 0 : 6) }
        .onAppear { landed = true }
        .padding(.top, ThreadSpacing.gap)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !open { shut.height = $0 } }
        #if DEBUG && targetEnvironment(simulator)
        .onReceive(NotificationCenter.default.publisher(for: LandingLog.toggleBlock)) { if $0.object as? String == block.id { toggle() } }
        #endif
        .task(id: block.entries.count) { await MessageCache.shared.prepare(WorkEntryList.texts(block)) }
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
