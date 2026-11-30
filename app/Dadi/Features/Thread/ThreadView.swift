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
    /// Opens the agent's sheet, where its activity is.
    let details: () -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    @Environment(FilesStore.self) private var fileStore

    @State private var messages: [DurableMessage]
    @State private var loaded: Bool
    @State private var loadError: String?
    @State private var quoted = 0
    @State private var received = 0
    /// Only for scrolling on demand. It starts unset: a position set to the bottom before the first layout, on a thread that
    /// already has its messages, resolved past the rows that were realized and left the thread blank until it was touched.
    /// `defaultScrollAnchor(.bottom)` opens the thread at its newest message.
    @State private var position = ScrollPosition()
    /// How far the thread's end is below the visible bottom and the visible height; the list's opacity, dipped during a long jump.
    @State private var reach: (below: CGFloat, height: CGFloat) = (0, 0)
    @State private var listOpacity: Double = 1
    @ReducedMotion private var reduceMotion
    /// True while the end of the thread is off screen.
    @State private var awayFromBottom = false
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

    init(agentId: String, draft: ThreadDraft, history: [DurableMessage]?, details: @escaping () -> Void) {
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
    private func presenting(_ source: AttachSource) -> Binding<Bool> {
        Binding { draft.attaching == source } set: { if !$0, draft.attaching == source { draft.attaching = nil } }
    }

    /// How strongly a message is washed: the quote just jumped to (a search's matches are washed in the text instead).
    private func wash(_ seq: Int) -> Double { highlighted == seq ? 0.3 : 0 }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.x5) {
                if let loadError {
                    ProblemLabel(loadError, font: .callout)
                }
                if loaded && messages.isEmpty && loadError == nil {
                    empty
                }
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    if index == 0 || !Calendar.current.isDate(messages[index - 1].createdAt, inSameDayAs: message.createdAt) {
                        DayMark(date: message.createdAt)
                    }
                    ThreadMessage(message: message, query: searching ? query.trimmingCharacters(in: .whitespaces) : "", current: found == message.seq, reveal: { reveal($0, before: message.seq) }, reply: { reply(to: message) }, details: details)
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
                        // No insertion transition: rows a scroll realises in the lazy stack would play it and ghost over the rows on screen.
                        .transition(.identity)
                }
                Color.clear
                    .frame(height: Spacing.x1)
                    .onScrollVisibilityChange(threshold: 0.01) { visible in
                        awayFromBottom = !visible
                    }
            }
            .scrollTargetLayout()
            .opacity(listOpacity)
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x3)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .animation(loaded ? Motion.settle : nil, value: messages)
            .animation(Motion.snap, value: matches)
        }
        .defaultScrollAnchor(.bottom)
        .onScrollGeometryChange(for: [CGFloat].self) { geometry in
            let visibleBottom = geometry.contentOffset.y + geometry.containerSize.height - geometry.contentInsets.bottom
            return [max(0, geometry.contentSize.height - visibleBottom), geometry.containerSize.height]
        } action: { _, values in
            reach = (values[0], values[1])
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .accessibilityIdentifier("thread-messages")
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(draft.focusing ? TapGesture().onEnded { draft.focusing = false } : nil)
        .safeAreaInset(edge: .top, spacing: 0) {
            HostPin(agentId: agentId, owner: name)
        }
        .overlay(alignment: .bottom) {
            ThreadFloat(state: presence.state, showsNewest: awayFromBottom && !searching) {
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
        .attachPickers(files: drafting.files, problem: drafting.photoProblem, library: presenting(.library), documents: presenting(.files), camera: camera, alerting: true)
        .boxLinks()
        .onDisappear { if draft.attaching == .camera { draft.attaching = nil } }
        .sensoryFeedback(.touch, trigger: draft.sent)
        .sensoryFeedback(.arrive, trigger: quoted)
        .sensoryFeedback(.arrive, trigger: received)
        .task(id: connections) { await load() }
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
        ToolbarItem(placement: .topBarTrailing) {
            Button { searching = true } label: { Label("Search in thread", systemImage: "magnifyingglass") }
                .accessibilityIdentifier("thread-search")
        }
        ToolbarItem(placement: .principal) {
            ThreadHeader(agentId: agentId, open: details)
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
        withAnimation(Motion.settle) { position.scrollTo(id: seq, anchor: .top) }
    }

    /// Scrolls the search to `seq` and makes it the current match; nothing when there is none.
    private func jump(to seq: Int?) {
        found = seq
        guard let seq else { return }
        withAnimation(Motion.settle) { position.scrollTo(id: seq, anchor: .center) }
    }

    /// Brings the newest message into view so the motion always reads as a scroll. Within two screens it is one real ease-out
    /// scroll. Farther away, rows between have only estimated heights, and animating across them yanks the page, so the
    /// list dips out for a moment, jumps (no animation) to a screen above the end, comes back, and the same short scroll
    /// settles on the newest message. Setting the position stops any momentum first. Reduce Motion: a plain jump.
    private func scrollToNewest() {
        var plain = Transaction(); plain.disablesAnimations = true
        if reduceMotion { return withTransaction(plain) { position.scrollTo(edge: .bottom) } }
        if reach.below <= reach.height * 2 || messages.count < 6 { return withAnimation(.easeOut(duration: 0.4)) { position.scrollTo(edge: .bottom) } }
        let landing = messages[messages.count - 4].seq
        Task {
            withAnimation(.easeOut(duration: 0.12)) { listOpacity = 0 }
            try? await Task.sleep(for: .milliseconds(120))
            withTransaction(plain) { position.scrollTo(id: landing, anchor: .top) }
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.easeOut(duration: 0.14)) { listOpacity = 1 }
            withAnimation(.easeOut(duration: 0.4)) { position.scrollTo(edge: .bottom) }
        }
    }
}
