import SwiftUI

/// One agent's thread: its history by day, live replies from Hath's events,
/// thaali's activity pill above the dock while the agent works or waits, a
/// caret beside it that returns to the newest message once the thread is
/// scrolled up. Replies are written in the thread's own composer at the foot of its page, which slides in and out with the page and rides the keyboard. Agent text runs the full
/// width as rendered markdown and scrolls up under the system navigation bar, whose title is the agent and whose subtitle says
/// what it is doing;
/// Ankur's words are sage bubbles. Holding a message lifts it with Copy,
/// Reply with quote, Share and, for the agent's, its activity. A quote waits above the dock and goes out as a
/// blockquote ahead of the reply. The agent's live browser and terminal are
/// pinned above the thread.
struct ThreadView: View {
    let agentId: String
    /// The thread's draft, which its composer writes into.
    let draft: ThreadDraft
    /// The messages Home read before opening the thread, shown from the first frame; nil when it has none.
    let history: [DurableMessage]?
    /// Opens the agent's sheet, where its activity is.
    let details: () -> Void
    /// True in portrait, where the dock's accessory is the closed composer and the field shows only while it has the keyboard;
    /// false in a landscape pane, which has no dock, so the bar stays at the foot of the pane.
    var docked = true

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(FilesStore.self) private var fileStore

    @State private var messages: [DurableMessage]
    @State private var loaded: Bool
    @State private var loadError: String?
    @State private var quoted = 0
    @State private var received = 0
    @Namespace private var glass
    /// Only for scrolling on demand. It starts unset: a position set to the bottom before the first layout, on a thread that
    /// already has its messages, resolved past the rows that were realized and left the thread blank until it was touched.
    /// `defaultScrollAnchor(.bottom)` opens the thread at its newest message.
    @State private var position = ScrollPosition()
    /// True while the end of the thread is off screen.
    @State private var awayFromBottom = false
    /// What the agent's newest message leaves open, for the tag on that message.
    @State private var standing: Standing?
    /// The message a tapped reply quote led to, shown briefly so the eye finds it.
    @State private var highlighted: Int?
    /// The camera the composer's plus opens, prepared ahead.
    @State private var camera = CameraModel()

    init(agentId: String, draft: ThreadDraft, history: [DurableMessage]?, docked: Bool = true, details: @escaping () -> Void) {
        self.agentId = agentId
        self.draft = draft
        self.history = history
        self.docked = docked
        self.details = details
        _messages = State(initialValue: history ?? [])
        _loaded = State(initialValue: history != nil)
    }

    private var name: String { threads.name(of: agentId) }
    /// What the agent is doing now.
    private var running: AgentRecord.Running { agents.running(of: agentId) }
    /// Changes each time Home's event stream reconnects; the thread reloads to catch what arrived while it was down.
    private var connections: Int { threads.connections }

    /// What makes the standing read again: a reconnect, a new message, or the agent starting or ending a wake.
    private struct StandingKey: Hashable {
        let connections: Int
        let working: Bool
        let newest: Int?
    }

    private var drafting: Bindable<ThreadDraft> { Bindable(draft) }

    /// Whether the thread is presenting `source`, which dismissing its picker clears.
    private func presenting(_ source: AttachSource) -> Binding<Bool> {
        Binding { draft.attaching == source } set: { if !$0, draft.attaching == source { draft.attaching = nil } }
    }

    /// The viewfinder the plus opens, in the thread's own surface.
    private var viewfinder: some View {
        @Bindable var draft = draft
        return CameraPanel(camera: camera, count: draft.files.count, dismissing: false, add: { draft.files.append($0) }, batch: $draft.shots, report: { draft.photoProblem = $0 }, close: { draft.attaching = nil })
            .frame(height: CameraPanel.height)
            .background(.black)
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let loadError {
                    ProblemLabel(loadError, font: .callout)
                        .padding(.vertical, Spacing.x5)
                }
                if loaded && messages.isEmpty && loadError == nil {
                    empty
                }
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    let previous = index > 0 ? messages[index - 1] : nil
                    if previous.map({ !Calendar.current.isDate($0.createdAt, inSameDayAs: message.createdAt) }) ?? true {
                        DayMark(date: message.createdAt)
                    }
                    ThreadMessage(message: message, opensGroup: previous.map { $0.fromUser != message.fromUser } ?? true, agentName: name, standing: standing, reveal: { reveal($0, before: message.seq) }, reply: { reply(to: message) }, details: details)
                        .id(message.seq)
                        .background {
                            if highlighted == message.seq {
                                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .fill(Color.sage.opacity(0.2))
                                    .padding(.horizontal, -Spacing.x1)
                                    .transition(.opacity)
                            }
                        }
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96, anchor: message.fromUser ? .bottomTrailing : .bottomLeading)), removal: .opacity))
                }
                Color.clear
                    .frame(height: 24)
                    .onScrollVisibilityChange(threshold: 0.01) { visible in
                        awayFromBottom = !visible
                    }
            }
            .scrollTargetLayout()
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x3)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .animation(loaded ? Motion.settle : nil, value: messages)
        }
        .defaultScrollAnchor(.bottom)
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(draft.focusing ? TapGesture().onEnded { draft.focusing = false } : nil)
        .safeAreaInset(edge: .top, spacing: 0) {
            HostPin(agentId: agentId, owner: name)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.x3) {
                GlassEffectContainer(spacing: Spacing.x1) {
                    HStack(spacing: Spacing.x2) {
                        if awayFromBottom {
                            Button {
                                withAnimation(Motion.settle) { position.scrollTo(edge: .bottom) }
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.sageText)
                                    .frame(width: ActivityPill.height, height: ActivityPill.height)
                                    .contentShape(.circle)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.tint(Color.bone.opacity(0.6)).interactive(), in: .circle)
                            .glassEffectID("caret", in: glass)
                            .accessibilityLabel("Scroll to newest message")
                        }
                        ActivityPill(running: running, glass: glass)
                    }
                }
                .animation(.spring(response: 0.42, dampingFraction: 0.82), value: awayFromBottom)
                if let sendError = draft.sendError {
                    ProblemLabel(sendError)
                        .transition(.opacity)
                }
                if let quote = draft.quote {
                    QuoteCard(message: quote, author: quote.fromUser ? "You" : name) {
                        withAnimation(Motion.snap) { draft.quote = nil }
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                if !draft.files.isEmpty {
                    @Bindable var draft = draft
                    FileStrip(files: $draft.files)
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomLeading)))
                }
                if draft.attaching == .camera {
                    viewfinder
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(Motion.snap, value: draft.focusing)
            .animation(Motion.settle, value: draft.files)
            .animation(Motion.settle, value: draft.attaching)
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x2)
            .padding(.bottom, composing ? 0 : Spacing.x2)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .navigationTitle(name)
        .navigationSubtitle(stateLine)
        .navigationBarTitleDisplayMode(.inline)
        .attachPickers(files: drafting.files, problem: drafting.photoProblem, library: presenting(.library), documents: presenting(.files), camera: camera, alerting: true)
        .boxLinks()
        .onDisappear { if draft.attaching == .camera { draft.attaching = nil } }
        .animation(Motion.snap, value: draft.quote)
        .animation(Motion.snap, value: draft.sendError)
        .sensoryFeedback(.touch, trigger: draft.sent)
        .sensoryFeedback(.arrive, trigger: quoted)
        .sensoryFeedback(.arrive, trigger: received)
        .task(id: connections) { await load() }
        .task(id: StandingKey(connections: connections, working: running.working, newest: messages.last?.seq)) {
            standing = try? await agents.standing(agentId: agentId)
        }
        .onChange(of: threads.live) { _, event in
            guard case .message(let id, let message)? = event, id == agentId, message.inHumanThread else { return }
            if insert(message), !message.fromUser { received += 1 }
            Task { await threads.markRead(agentId: agentId, through: message.seq) }
        }
        .onChange(of: draft.delivered) { _, message in
            if let message { insert(message) }
        }
    }

    /// What the agent is doing, under its name in the bar; empty at rest.
    private var stateLine: String {
        let word = running.mark(at: .now)?.word ?? ActivityLabel.text(running) ?? ""
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    /// Whether the field is on screen: while it has the keyboard, or always in a pane.
    private var composing: Bool { draft.focusing || !docked }

    /// The thread's composer, mounted for as long as the thread is: closing collapses it in the same motion as the keyboard
    /// going down (whatever closed it: a tap on the thread, a swipe down, a send, a tab change, the drawer), so no frame lacks it
    /// and nothing jumps. The plus's menu is drawn in place and leaves the keyboard up.
    private var composer: some View {
        Composer(form: .thread, text: drafting.text, files: drafting.files, placeholder: "Message \(name)\u{2026}", busy: draft.sending, focusing: draft.focusing, focusLost: { draft.focusing = false }, focusGained: { draft.focusing = true }, choose: { draft.attaching = $0 }) { draft.send(threads: threads, files: fileStore, to: agentId) }
            .padding(.horizontal, Spacing.x4)
            .padding(.bottom, Spacing.x2)
            .frame(height: composing ? nil : 0, alignment: .top)
            .opacity(composing ? 1 : 0)
            .allowsHitTesting(composing)
            .accessibilityHidden(!composing)
            .animation(Motion.snap, value: composing)
    }

    private var empty: some View {
        VStack(spacing: Spacing.x2) {
            Text(name).font(.headline).foregroundStyle(.ink)
            Text("No messages yet. Say something to get it started.")
                .font(.callout)
                .foregroundStyle(.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private func load() async {
        do {
            let shown = try await threads.messages(agentId: agentId).shown
            var quiet = Transaction()
            quiet.disablesAnimations = !loaded
            withTransaction(quiet) { messages = shown }
            loadError = nil
            if let newest = messages.last { Task { await threads.markRead(agentId: agentId, through: newest.seq) } }
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
        loaded = true
    }

    /// Adds `message` in seq order unless it is already shown; true when added.
    @discardableResult
    private func insert(_ message: DurableMessage) -> Bool {
        guard message.kind != .notice, message.kind != .utterance, !messages.contains(where: { $0.seq == message.seq }) else { return false }
        messages.append(message)
        messages.sort { $0.seq < $1.seq }
        return true
    }

    /// Scrolls to the message `quote` was taken from, the nearest one before `seq`, and marks it for a moment. The quote carries
    /// no id, so it is matched by its opening words; nothing happens when that message is not in the loaded history.
    private func reveal(_ quote: String, before seq: Int) {
        let opening = quote.hasSuffix("\u{2026}") ? String(quote.dropLast()) : quote
        guard let original = messages.last(where: { $0.seq < seq && plainText($0.content).hasPrefix(opening) }) else { return }
        withAnimation(Motion.settle) {
            position.scrollTo(id: original.seq, anchor: .center)
            highlighted = original.seq
        }
        Task {
            do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
            withAnimation(Motion.settle) { highlighted = nil }
        }
    }

    /// Quotes `message` over the composer.
    private func reply(to message: DurableMessage) {
        quoted += 1
        withAnimation(Motion.snap) { draft.reply(to: message) }
        draft.focusing = true
    }
}
