import SwiftUI

/// One agent's thread, as thaali draws it: its history as Hath serves it (GET /agents/:id/thread, pages merged by key in
/// ThreadHistory), messages by day with the agent's finished work between them as status pills and its thoughts at the root,
/// and the live status pill above the composer while the agent works or waits. The newest page is read again on each of the
/// agent's `message` and `work_changed` events; View more at the top reads the page before, keeping what is on screen in
/// place. The thread owns its bottom (the tab bar steps aside, as in Messages): the composer rides the keyboard at the foot
/// with the scroll-to-newest button beside the pill. Agent text runs the full width as rendered markdown and scrolls up under
/// the navigation bar, which holds the system's back button, the agent's orb and name (tap for its sheet) and search. Ankur's
/// words are soft sage bubbles. Holding a message lifts it with Copy, Reply with quote, Share and, for the agent's, its
/// activity. The agent's live browser and terminal are pinned above the thread.
struct ThreadView: View {
    let agentId: String
    /// The thread's draft, which its composer writes into.
    let draft: ThreadDraft
    /// Opens an agent's sheet: this thread's agent from the header and messages.
    let details: (String) -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    @State private var loadError: String?
    @State private var quoted = 0
    @State private var received = 0
    /// Scrolls to a message on demand (a quote, a search match, the first unread); a reader rather than a bound position,
    /// which re-evaluated the whole thread on every row passed. `defaultScrollAnchor(.bottom)` opens it at its newest.
    @State private var proxy: ScrollViewProxy?
    @ReducedMotion private var reduceMotion
    /// Carries the list to its newest message as a finger would, frame by frame (see ThreadScroller for why not `scrollTo`).
    @State private var scroller = ThreadScroller()
    /// The finished blocks Ankur opened, by id: a block opens only when he opens it, whatever its pages bring.
    @State private var openBlocks: Set<String> = []
    /// The live pill is open.
    @State private var liveOpen = false
    /// The block that last landed from the live pill, until Hath's presence moves on.
    @State private var landed: String?
    /// How many pages the thread has read on its own to make a cut-off oldest block whole.
    @State private var autoPages = 0
    /// True while the newest message is more than a screen away, which brings the scroll-to-newest button.
    @State private var farFromBottom = false
    /// True while the list rests at its end, so the live pill lands in the thread by flying there.
    @State private var atEnd = true
    /// The visible height of the thread, which bounds the open live pill.
    @State private var visibleHeight: CGFloat = 600
    /// True once Ankur has scrolled this thread with his finger; until then the button never shows. The view is rebuilt per
    /// agent, so each thread starts unarmed.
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
    /// True once the unread point has been taken, which reading the thread must not move.
    @State private var unreadTaken = false
    /// Whether the search field has the keyboard; tied to `searching` so its close button really closes it.
    @FocusState private var searchFocused: Bool
    @Namespace private var flight

    /// The pages read beyond the first to make a cut-off oldest block whole before asking with a button.
    static let autoPageLimit = 10

    private var name: String { threads.name(of: agentId) }
    private var presence: Presence { agents.presence(of: agentId) }
    private var history: ThreadHistory? { threads.history[agentId] }
    private var messages: [DurableMessage] { history?.messages.shown ?? [] }
    private var running: WorkBlock? { history?.running }
    private var drafting: Bindable<ThreadDraft> { Bindable(draft) }
    /// What reads the newest page again: a reconnect, the agent's work changing, a message in its thread, Ankur's send.
    private var newestTriggers: [Int] {
        [threads.connections, agents.workChanges[agentId] ?? 0, threads.messageChanges[agentId] ?? 0, draft.delivered?.seq ?? 0]
    }

    /// Whether the thread is presenting `source`, which dismissing its picker clears.
    private func presenting(_ source: AddSource) -> Binding<Bool> {
        Binding { draft.adding == source } set: { if !$0, draft.adding == source { draft.adding = nil } }
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ThreadTop(agentId: agentId, name: name, history: history, loadError: loadError) { Task { await older() } }
                    ForEach(ThreadRow.rows(history?.items ?? [])) { row($0) }
                    Color.clear
                        .frame(height: ThreadSpacing.end + (ThreadFloat.kind(state: presence.state, running: running != nil, landed: landed != nil) != nil ? StatusPillKind.height + Spacing.x2 : 0))
                        .id(ThreadScroller.end)
                }
                .background { scroller.probe() }
                .padding(.horizontal, Spacing.x4)
                .padding(.top, Spacing.x3)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .animation(Motion.snap, value: matches)
            }
            .defaultScrollAnchor(.bottom)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .accessibilityIdentifier("thread-messages")
            .onScrollGeometryChange(for: Bool.self) { ThreadView.isFar($0, wasFar: farFromBottom) } action: { farFromBottom = $1 }
            .onScrollGeometryChange(for: Bool.self) { ThreadScroller.distanceToEnd($0) <= 120 } action: { atEnd = $1 }
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { visibleHeight = $1 }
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
        .overlay(alignment: .top) { HostPin(agentId: agentId, owner: name) }
        .overlay(alignment: .bottom) {
            ThreadFloat(agentId: agentId, state: presence.state, running: running, landed: landed, open: $liveOpen, flight: flight, flies: atEnd && !reduceMotion,
                        showsNewest: userScrolled && farFromBottom && !searching, bodyLimit: min(visibleHeight * 0.6, 480)) { scroller.toBottom(animated: !reduceMotion) }
        }
        .animation(reduceMotion ? nil : Motion.flight, value: running?.id)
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
        .task(id: newestTriggers) { await readNewest() }
        .task(id: history?.opensCutOff == true ? history?.nextBefore : nil) { await wholeOldestBlock() }
        .onChange(of: running?.id) { old, new in
            guard let old, old != new else { return }
            landed = old
            liveOpen = false
        }
        .onChange(of: presence.state) { landed = nil }
        .onChange(of: messages.last?.seq) { old, new in
            guard let old, let new, new > old, messages.last?.fromUser == false else { return }
            received += 1
        }
    }

    @ViewBuilder
    private func row(_ row: ThreadRow) -> some View {
        switch row {
        case .work(let block):
            WorkBlockRow(agentId: agentId, block: block, open: openBlocks.contains(block.id), toggle: { toggle(block.id) },
                         earlier: history?.isPartial(block) == true ? earlier : nil, flight: flight)
        case .message(let message, let previous, let afterWork):
            if previous == nil { DayMark(date: message.createdAt).padding(.top, message.seq == messages.first?.seq ? 0 : ThreadSpacing.gap) }
            ThreadMessage(message: message, opening: ThreadSpacing.opening(of: message, after: afterWork ? nil : previous),
                          query: searching ? query.trimmingCharacters(in: .whitespaces) : "", current: found == message.seq,
                          reveal: { reveal($0, before: message.seq) }, reply: { reply(to: message) }, details: { details(agentId) })
                .id(message.seq)
                .background {
                    if highlighted == message.seq {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .fill(Color.sage.opacity(0.3))
                            .padding(-Spacing.x1)
                            .transition(.opacity)
                    }
                }
                .padding(.top, ThreadSpacing.above(message, after: previous))
                // No insertion transition: rows a scroll realises in the lazy stack would play it and ghost over the rows on screen.
                .transition(.identity)
        }
    }

    /// The cut-off oldest block's earlier steps: being read, or a button once the thread stopped reading on its own.
    private var earlier: WorkBody.Earlier {
        WorkBody.Earlier(loading: threads.readingOlder.contains(agentId), error: threads.olderErrors[agentId]) { Task { await older() } }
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

    /// Reads the newest page and merges it in, sets the live thought from its running block's call in flight, takes the first
    /// unread message the first time, and marks the thread read through its newest message.
    private func readNewest() async {
        do {
            guard let page = try await threads.readNewest(agentId: agentId) else { return }
            agents.seedThought(agentId: agentId, inFlight: page.running?.inFlight)
            loadError = nil
            takeUnread()
            if let newest = messages.last { await threads.markRead(agentId: agentId, through: newest.seq) }
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Reads the page before the oldest held, keeping what is on screen where it is.
    private func older() async {
        scroller.keepPlace()
        await threads.readOlder(agentId: agentId)
        scroller.releasePlace()
    }

    /// Reads older pages on its own while the oldest held block is missing its earlier steps, up to `autoPageLimit`, so a long
    /// block never shows cut off; past that its pill offers Show earlier steps.
    private func wholeOldestBlock() async {
        guard history?.opensCutOff == true, autoPages < Self.autoPageLimit, threads.olderErrors[agentId] == nil else { return }
        autoPages += 1
        await older()
    }

    /// Opens or shuts the finished block `id` as the pill grows (at once under Reduce Motion), holding the list's scroll
    /// position meanwhile.
    private func toggle(_ id: String) {
        let flip = { if openBlocks.remove(id) == nil { openBlocks.insert(id) } }
        if reduceMotion { flip(); return }
        scroller.hold(for: 0.4)
        withAnimation(Motion.grow) { flip() }
    }

    /// Scrolls to the message `quote` was taken from, the nearest one before `seq`, and marks it for a moment; nothing when
    /// that message is not in the held history.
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

    /// Opens the thread at the first message that was unread, the first time it is read, before reading it marks it read.
    private func takeUnread() {
        guard !unreadTaken else { return }
        unreadTaken = true
        guard let summary = threads.threads.first(where: { $0.agentId == agentId }), summary.unread > 0,
              let seq = ThreadSearch.firstUnread(in: messages, after: summary.readSeq ?? 0) else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(Motion.settle) { proxy?.scrollTo(seq, anchor: .top) }
        }
    }

    /// Scrolls the search to `seq` and makes it the current match; nothing when there is none.
    private func jump(to seq: Int?) {
        found = seq
        guard let seq else { return }
        withAnimation(Motion.settle) { proxy?.scrollTo(seq, anchor: .center) }
    }
}
