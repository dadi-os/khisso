import SwiftUI

/// One agent's thread: its history by day, live replies from Hath's events,
/// thaali's activity pill above the dock while the agent works or waits, a
/// caret beside it that returns to the newest message once the thread is
/// scrolled up. Replies are written in the thread's own composer at the foot of its page, which slides in and out with the page and rides the keyboard. Agent text runs the full
/// width on the field as rendered markdown and scrolls up under the bars;
/// Ankur's words are sage bubbles. Holding a message lifts it with Copy,
/// Reply with quote, Share and, for the agent's, its activity. A quote waits above the dock and goes out as a
/// blockquote ahead of the reply. The agent's live browser and terminal are
/// pinned above the thread.
struct ThreadView: View {
    let hath: HathClient
    /// Nas, for the agent's pinned browser and terminal.
    let nas: NasClient
    let agentId: String
    let name: String
    /// The newest event from Home's stream; messages for this agent are added.
    let live: HathEvent?
    /// What the agent is doing now.
    let running: AgentRecord.Running
    /// What the running wake has done so far.
    let counts: WakeCounts?
    /// Changes each time Home's event stream reconnects; the thread reloads to
    /// catch what arrived while it was down.
    let connections: Int
    /// The thread's draft, which its composer writes into.
    let draft: ThreadDraft
    /// The messages Home read before opening the thread, shown from the first frame; nil when it has none.
    let history: [DurableMessage]?
    /// Ankur has seen the thread through this message.
    let read: (Int) -> Void
    /// Opens the agent's sheet, where its activity is.
    let details: () -> Void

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

    init(hath: HathClient, nas: NasClient, agentId: String, name: String, live: HathEvent?, running: AgentRecord.Running, counts: WakeCounts?, connections: Int, draft: ThreadDraft, history: [DurableMessage]?, read: @escaping (Int) -> Void, details: @escaping () -> Void) {
        self.hath = hath
        self.nas = nas
        self.agentId = agentId
        self.name = name
        self.live = live
        self.running = running
        self.counts = counts
        self.connections = connections
        self.draft = draft
        self.history = history
        self.read = read
        self.details = details
        _messages = State(initialValue: history ?? [])
        _loaded = State(initialValue: history != nil)
    }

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
                        .padding(.vertical, 20)
                }
                if loaded && messages.isEmpty && loadError == nil {
                    empty
                }
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    let previous = index > 0 ? messages[index - 1] : nil
                    if previous.map({ !Calendar.current.isDate($0.createdAt, inSameDayAs: message.createdAt) }) ?? true {
                        DayMark(date: message.createdAt)
                    }
                    bubble(message, opensGroup: previous.map { $0.fromUser != message.fromUser } ?? true)
                        .id(message.seq)
                        .background {
                            if highlighted == message.seq {
                                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .fill(Color.sage.opacity(0.2))
                                    .padding(.horizontal, -6)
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
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .animation(loaded ? Motion.settle : nil, value: messages)
        }
        .defaultScrollAnchor(.bottom)
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(draft.focusing ? TapGesture().onEnded { draft.focusing = false } : nil)
        .scrollEdgeEffectHidden(true, for: .bottom)
        .scrollEdgeEffectHidden(true, for: .top)
        .scrollEdge(.top, size: ScrollEdge.threadTop)
        .scrollEdge(.bottom, size: ScrollEdge.threadBottom)
        .safeAreaInset(edge: .top, spacing: 0) {
            HostPin(hath: hath, nas: nas, agentId: agentId, owner: name)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                GlassEffectContainer(spacing: 6) {
                    HStack(spacing: 10) {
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
                        ActivityPill(running: running, counts: counts, glass: glass)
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
                if draft.focusing {
                    Composer(form: .thread, text: drafting.text, files: drafting.files, placeholder: "Message \(name)\u{2026}", busy: draft.sending, focusing: true, focusLost: { draft.focusing = false }, choose: { draft.attaching = $0 }) { draft.send(hath, nas: nas, to: agentId) }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(Motion.snap, value: draft.focusing)
            .animation(Motion.settle, value: draft.files)
            .animation(Motion.settle, value: draft.attaching)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .navigationTitle(name)
        .attachPickers(files: drafting.files, problem: drafting.photoProblem, library: presenting(.library), documents: presenting(.files), camera: camera, alerting: true)
        .boxLinks(nas: nas)
        .onDisappear { if draft.attaching == .camera { draft.attaching = nil } }
        .animation(Motion.snap, value: draft.quote)
        .animation(Motion.snap, value: draft.sendError)
        .sensoryFeedback(.touch, trigger: draft.sent)
        .sensoryFeedback(.arrive, trigger: quoted)
        .sensoryFeedback(.arrive, trigger: received)
        .task(id: connections) { await load() }
        .task(id: StandingKey(connections: connections, working: running.working, newest: messages.last?.seq)) {
            standing = try? await Standing.read(hath: hath, agentId: agentId)
        }
        .onChange(of: live) { _, event in
            guard case .message(let id, let message)? = event, id == agentId, message.inHumanThread else { return }
            if insert(message), !message.fromUser { received += 1 }
            read(message.seq)
        }
        .onChange(of: draft.delivered) { _, message in
            if let message { insert(message) }
        }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Text(name).font(.headline).foregroundStyle(.ink)
            Text("No messages yet. Say something to get it started.")
                .font(.callout)
                .foregroundStyle(.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    /// What holding a message offers.
    @ViewBuilder
    private func actions(_ message: DurableMessage) -> some View {
        Button { UIPasteboard.general.string = plainText(message.content) } label: { Label("Copy", systemImage: "doc.on.doc") }
        Button { UIPasteboard.general.string = message.content } label: { Label("Copy as Markdown", systemImage: "doc.on.doc.fill") }
        Button { reply(to: message) } label: { Label("Reply", systemImage: "arrowshape.turn.up.left") }
        ShareLink(item: message.content) { Label("Share", systemImage: "square.and.arrow.up") }
        if !message.fromUser {
            Button(action: details) { Label("Show activity", systemImage: "clock.arrow.circlepath") }
        }
    }

    @ViewBuilder
    private func bubble(_ message: DurableMessage, opensGroup: Bool) -> some View {
        if message.fromUser {
            let parts = ReplyQuote(message.content)
            let opening = BoxLink.leading(in: parts.body)
            VStack(alignment: .trailing, spacing: 6) {
                ForEach(Array(opening.links.enumerated()), id: \.offset) { _, link in
                    FileChip(link: link) { Text(link.name).font(.footnote.weight(.medium)).foregroundStyle(.ink).lineLimit(1) }
                }
                if parts.quote != nil || !opening.rest.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        if let quote = parts.quote {
                            ReplyQuoteBlock(text: quote, onSage: true) { reveal(quote, before: message.seq) }
                        }
                        if !opening.rest.isEmpty {
                            Text(InlineMarkdown.attributed(opening.rest))
                                .font(.body)
                                .foregroundStyle(.bone)
                                .tint(.bone)
                        }
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .background(.sageDeep, in: .rect(cornerRadius: Radius.panel, style: .continuous))
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.panel, style: .continuous))
                    .contextMenu { actions(message) }
                }
                time(message)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 56)
            .padding(.top, opensGroup ? 22 : 12)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if opensGroup {
                    Text(name).font(.footnote.weight(.semibold)).foregroundStyle(.inkMuted)
                }
                AgentMarkdown(source: message.content, selectable: false)
                    .contextMenu { actions(message) } preview: {
                        AgentMarkdown(source: message.content, selectable: false)
                            .padding(16)
                            .frame(width: 340, alignment: .leading)
                            .background(Color.boneRaised)
                    }
                HStack(spacing: 8) {
                    time(message)
                    if let tag = standingTag(message) { tag }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, opensGroup ? 24 : 16)
        }
    }

    /// The tag on the agent's newest message when it is parked on Ankur's answer or blocked.
    private func standingTag(_ message: DurableMessage) -> Text? {
        guard let standing, standing.seq == message.seq else { return nil }
        let blocked = standing.kind == .blocked
        return Text(blocked ? "Blocked" : "Needs your input")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(blocked ? Color.lateInk : Color.tideText)
    }

    /// A message's time under it, as thaali marks each message, so one message
    /// is easy to tell from the next.
    private func time(_ message: DurableMessage) -> some View {
        Text(message.createdAt, format: .dateTime.hour().minute())
            .font(.caption2)
            .foregroundStyle(.inkFaint)
    }

    private func load() async {
        do {
            let shown = try await hath.messages(agentId: agentId).shown
            var quiet = Transaction()
            quiet.disablesAnimations = !loaded
            withTransaction(quiet) { messages = shown }
            loadError = nil
            if let newest = messages.last { read(newest.seq) }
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

/// A day's heading in a thread: Today, Yesterday, or the date.
private struct DayMark: View {
    let date: Date

    var body: some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.inkFaint)
            .frame(maxWidth: .infinity)
            .padding(.top, 22)
            .padding(.bottom, 4)
    }

    private var label: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}
