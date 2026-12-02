import SwiftUI

/// One agent's thread, as thaali's sidebar draws it: its history by day, live replies from Hath's events, and the activity
/// chip above the composer while the agent works or waits. The thread owns its bottom (the tab bar steps aside, as in
/// Messages): the composer rides the keyboard at the foot with the scroll-to-newest button beside the chip. Agent text runs the
/// full width as rendered markdown and scrolls up under the navigation bar, which holds the system's back button, the agent's
/// orb and name (tap for its sheet) and one ellipsis menu (the sheet, search, first unread, Stop). Ankur's words are soft sage
/// bubbles. Holding a message lifts it with Copy, Reply with quote, Share and, for the agent's, its activity. A quote waits
/// above the composer and goes out as a blockquote ahead of the reply. The agent's live browser and terminal are pinned above
/// the thread.
struct ThreadView: View {
    let agentId: String
    /// The thread's draft, which its composer writes into.
    let draft: ThreadDraft
    /// The messages Home read before opening the thread, shown from the first frame; nil when it has none.
    let history: [DurableMessage]?
    /// Opens an agent's sheet: this thread's agent from the header and messages, another agent a run names.
    let details: (String) -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(FilesStore.self) private var fileStore

    @State private var messages: [DurableMessage]
    @State private var loaded: Bool
    @State private var loadError: String?
    @State private var quoted = 0
    @State private var received = 0
    /// Scrolls to a message on demand (a quote, a search match, the first unread). A reader rather than a bound
    /// `ScrollPosition`: with a bound position the scroll view writes the top row's id back on every row it passes, which
    /// re-evaluated the whole thread and its visible rows many times a second while it scrolled.
    /// `defaultScrollAnchor(.bottom)` opens the thread at its newest message.
    @State private var proxy: ScrollViewProxy?
    @ReducedMotion private var reduceMotion
    /// Carries the list to its newest message as a finger would, frame by frame (see ThreadScroller for why not `scrollTo`).
    @State private var scroller = ThreadScroller()
    @State private var work = ThreadWork()
    /// True while the newest message is more than a screen away, which brings the scroll-to-newest button.
    @State private var farFromBottom = false
    /// True once Ankur has scrolled this thread with his finger. Until then the button never shows: opening, loading, the
    /// first-unread jump, new messages, search and quote jumps all move or measure the list without him, and the lazy stack's
    /// estimated height can read as far from the end. The view is rebuilt per agent, so each thread starts unarmed.
    @State private var userScrolled = false
    /// The message a tapped reply quote led to, shown briefly so the eye finds it.
    @State private var highlighted: Int?
    /// The camera the composer's plus opens, prepared ahead.
    @State private var camera = CameraModel()
    /// True while the search field is up.
    @State private var searching = false
    @State private var query = ""
    /// The messages that hold the query, oldest first, and the one the search last jumped to.
    @State private var matches: [Int] = []
    @State private var found: Int?
    /// The first message that was unread when the thread opened, which the thread opens at; nil when there was none.
    @State private var firstUnread: Int?
    /// True once the unread point has been taken, which reading the thread must not move.
    @State private var unreadTaken = false
    /// Whether the search field has the keyboard; tied to `searching` so its close button really closes it.
    @FocusState private var searchFocused: Bool

    init(agentId: String, draft: ThreadDraft, history: [DurableMessage]?, details: @escaping (String) -> Void) {
        self.agentId = agentId
        self.draft = draft
        self.history = history
        self.details = details
        _messages = State(initialValue: history ?? [])
        _loaded = State(initialValue: history != nil)
    }

    private var name: String { threads.name(of: agentId) }
    /// What Hath says the agent is doing now.
    private var presence: Presence { agents.presence(of: agentId) }
    /// Changes each time Home's event stream reconnects; the thread reloads to catch what arrived while it was down.
    private var connections: Int { threads.connections }

    private var drafting: Bindable<ThreadDraft> { Bindable(draft) }

    /// Whether the thread is presenting `source`, which dismissing its picker clears.
    private func presenting(_ source: AddSource) -> Binding<Bool> {
        Binding { draft.adding == source } set: { if !$0, draft.adding == source { draft.adding = nil } }
    }

    /// How strongly a message is washed: the quote just jumped to (a search's matches are washed in the text instead).
    private func wash(_ seq: Int) -> Double { highlighted == seq ? 0.3 : 0 }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let loadError {
                        ProblemLabel(loadError, font: .callout)
                    }
                    if loaded && messages.isEmpty && loadError == nil {
                        empty
                    }
                    WorkBlockRow(model: work, agentId: agentId, block: work.blocks[WorkBlock.id(after: nil)], resizing: scroller.hold) { scroller.show($0, animated: !reduceMotion) }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        let previous = index > 0 && Calendar.current.isDate(messages[index - 1].createdAt, inSameDayAs: message.createdAt) ? messages[index - 1] : nil
                        if previous == nil { DayMark(date: message.createdAt).padding(.top, index == 0 ? 0 : ThreadSpacing.gap) }
                        ThreadMessage(message: message, opening: ThreadSpacing.opening(of: message, after: previous.flatMap { work.blocks[WorkBlock.id(after: $0.seq)] == nil ? $0 : nil }), query: searching ? query.trimmingCharacters(in: .whitespaces) : "", current: found == message.seq, reveal: { reveal($0, before: message.seq) }, reply: { reply(to: message) }, details: { details(agentId) })
                            .id(message.seq)
                            .background {
                                if wash(message.seq) > 0 {
                                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                        .fill(Color.sage.opacity(wash(message.seq)))
                                        .padding(.horizontal, -Spacing.x1)
                                        .padding(.vertical, -Spacing.x1)
                                        .transition(.opacity)
                                }
                            }
                            .padding(.top, ThreadSpacing.above(message, after: previous))
                            // No insertion transition: rows a scroll realises in the lazy stack would play it and ghost over the rows on screen.
                            .transition(.identity)
                        WorkBlockRow(model: work, agentId: agentId, block: work.blocks[WorkBlock.id(after: message.seq)], resizing: scroller.hold) { scroller.show($0, animated: !reduceMotion) }
                    }
                    if let problem = work.problem { ProblemLabel("Could not read the work: \(problem)").padding(.top, ThreadSpacing.gap) }
                    Color.clear
                        .frame(height: ThreadSpacing.end + (ActivityChip.label(presence.state) != nil ? ActivityChip.height + Spacing.x2 : 0)).id(ThreadScroller.end)
                }
                    .background { scroller.probe() }
                .padding(.horizontal, Spacing.x4)
                .padding(.top, Spacing.x3)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .animation(loaded ? Motion.settle : nil, value: messages)
                .animation(Motion.snap, value: matches)
            }
            .defaultScrollAnchor(.bottom)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .accessibilityIdentifier("thread-messages")
            .onScrollGeometryChange(for: Bool.self) { geometry in
                ThreadView.isFar(geometry, wasFar: farFromBottom)
            } action: { _, far in
                farFromBottom = far
            }
            .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { scroller.keepEnd(from: $0, to: $1) }
            .onScrollPhaseChange { _, phase in
                if phase == .tracking || phase == .interacting { userScrolled = true }
                if phase == .idle { scroller.settled(animated: !reduceMotion) }
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(DockClearance())
            .onAppear { proxy = reader; scroller.reveal = { reader.scrollTo(ThreadScroller.end, anchor: .bottom) } }
        }
        .simultaneousGesture(draft.focusing ? TapGesture().onEnded { draft.focusing = false } : nil)
        .overlay(alignment: .top) {
            HostPin(agentId: agentId, owner: name)
        }
        .overlay(alignment: .bottom) {
            ThreadFloat(state: presence.state, showsNewest: userScrolled && farFromBottom && !searching) {
                scrollToNewest()
            }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            ThreadFoot(agentId: agentId, name: name, draft: draft, camera: camera, composing: !searching,
                       search: (matches.count, found.flatMap { matches.firstIndex(of: $0) }), step: { jump(to: ThreadSearch.step(from: found, in: matches, by: $0)) })
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { bar }
        .searchable(text: $query, isPresented: $searching, prompt: "Search this thread")
        .searchToolbarBehavior(.minimize)
        .searchFocused($searchFocused)
        .onChange(of: searchFocused) { _, focused in if !focused && query.isEmpty { searching = false } }
        .onSubmit(of: .search) { jump(to: ThreadSearch.next(after: found, in: matches)) }
        .onChange(of: query) { _, words in
            matches = ThreadSearch.matches(in: messages, for: words)
            jump(to: ThreadSearch.next(after: nil, in: matches))
        }
        .onChange(of: searching) { _, now in
            if now { searchFocused = true } else { (query, matches, found) = ("", [], nil); searchFocused = false }
        }
        .addPickers(files: drafting.files, text: drafting.text, problem: drafting.photoProblem, library: presenting(.library), documents: presenting(.files), box: presenting(.box), camera: camera, alerting: true)
        .boxLinks()
        .onDisappear { if draft.adding == .camera { draft.adding = nil } }
        .sensoryFeedback(.touch, trigger: draft.sent)
        .sensoryFeedback(.arrive, trigger: quoted)
        .sensoryFeedback(.arrive, trigger: received)
        .task(id: connections) { await load() }
        .task(id: [connections, agents.workChanges[agentId] ?? 0, messages.first?.seq ?? 0]) { await work.load(agentId: agentId, since: messages.first?.seq, agents: agents) }
        .onChange(of: threads.live) { _, event in
            guard case .message(let id, let message)? = event, id == agentId, message.inHumanThread else { return }
            if insert(message), !message.fromUser { received += 1 }
            Task { await threads.markRead(agentId: agentId, through: message.seq) }
        }
        .onChange(of: draft.delivered) { _, message in
            if let message { insert(message) }
        }
    }

    /// The bar: the routing mark while Dadi routes, the search button, and the agent's orb and name, which opens its sheet.
    @ToolbarContentBuilder
    private var bar: some ToolbarContent {
        if threads.routing {
            ToolbarItem(placement: .topBarTrailing) { DadiMark(size: 26, active: true) }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
        ToolbarItem(placement: .principal) {
            ThreadHeader(agentId: agentId, open: { details(agentId) })
        }
        .sharedBackgroundVisibility(.hidden)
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
            takeUnread()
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
        guard message.conversational, !messages.contains(where: { $0.seq == message.seq }) else { return false }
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
            proxy?.scrollTo(original.seq, anchor: .center)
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

    /// Notes the first unread message the first time the thread is read, before reading it marks everything read.
    private func takeUnread() {
        guard !unreadTaken else { return }
        unreadTaken = true
        guard let summary = threads.threads.first(where: { $0.agentId == agentId }), summary.unread > 0 else { return }
        firstUnread = ThreadSearch.firstUnread(in: messages, after: summary.readSeq ?? 0)
        if let seq = firstUnread {
            Task {
                try? await Task.sleep(for: .milliseconds(250))
                jumpToUnread(seq)
            }
        }
    }

    /// Scrolls to the first message that was unread when the thread opened.
    private func jumpToUnread(_ seq: Int) {
        withAnimation(Motion.settle) { proxy?.scrollTo(seq, anchor: .top) }
    }

    /// Scrolls the search to `seq` and makes it the current match; nothing when there is none.
    private func jump(to seq: Int?) {
        found = seq
        guard let seq else { return }
        withAnimation(Motion.settle) { proxy?.scrollTo(seq, anchor: .center) }
    }

    /// Scrolls to the newest message: a real ease-out scroll that first ends any momentum, moved frame by frame like a fling so
    /// the rows it builds on the way never animate across each other; Reduce Motion goes there at once.
    private func scrollToNewest() {
        scroller.toBottom(animated: !reduceMotion)
    }
}
