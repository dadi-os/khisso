import SwiftUI

/// One agent's thread: its history as Hath serves it (GET /agents/:id/thread, pages merged in ThreadHistory) drawn as one
/// plain column of finished rows (``ThreadRow``) in the system's scroll view. Every message is parsed before its row
/// exists, so each row's height is exact the first time it is laid out, and the scroll view is left to do all of the
/// scrolling: it opens at the newest message and stays there as messages arrive, as the keyboard and the dock move and as
/// the composer grows (its bottom anchor), and it leaves the reader where they are when they have scrolled away. The one
/// scroll this view asks for is the jump to the newest message (and to the end as the owner sends). Between the messages sit
/// the agent's finished work blocks, each a status pill (WorkBlockRow); the block the agent is in is the live pill floating
/// above the composer (ThreadFloat), and lands in the thread as its row when the pill lets it go. A message the owner sends
/// shows at the end at once (ThreadDraft.outgoing). The newest page is read again on each of the agent's `message` and
/// `work_changed` events; View more at the top brings the page before.
struct ThreadView: View {
    let agentId: String
    /// The thread's draft, which the composer writes into while this thread is open.
    let draft: ThreadDraft
    /// Opens an agent's sheet: this thread's agent from the header.
    let details: (String) -> Void

    @Environment(ThreadsStore.self) var threads
    @Environment(AgentsStore.self) var agents
    @Environment(FilesStore.self) private var files
    @Environment(\.scenePhase) private var scenePhase
    @ReducedMotion var reduceMotion

    /// The thread's rows, built from its history once every message in it is parsed; nil until the first build.
    @State var rows: [ThreadRow]?
    /// The history the rows were built from, which the live pill reads too, so the pill letting a block go and the
    /// block's row appearing are one update.
    @State private var drawn: ThreadHistory?
    /// The oldest message drawn. A thread draws its newest `page` rows and View more brings the page before, so a long history
    /// costs no more to open than a short one.
    @State var oldest: String?
    /// True from View more until the page it asked Hath for is drawn.
    @State private var wantsOlder = false
    /// Where the thread is scrolled to: its newest message as it opens, and again when the newest button asks.
    @State var position = ScrollPosition(edge: .bottom)
    /// True while the newest message is more than a screen below what is shown, which brings the newest button.
    @State private var far = false
    /// The live pill is open.
    @State private var liveOpen = false
    /// The block the live pill carries, which it keeps while the agent is not at rest (ThreadHistory.carried), and what the
    /// pill last said. In the update the pill lets the block go this still names it, so its row knows it is the pill landing.
    @State private var held: String?
    @State private var said = StatusPillKind.working
    /// The thread's place, kept through View more.
    @State private var place = Place()

    /// How far the top of what is shown is from the thread's end, noted as it scrolls, and whether that distance is being
    /// kept: from View more until the owner next scrolls or a message arrives, rows drawn above leave the line being read
    /// where it is. Outside the view's state, so noting it redraws nothing and the scroll view reads it as it is.
    private final class Place {
        var fromEnd: CGFloat = 0
        var holding = false
        /// The content's height and how much of it lies below what is shown, as last laid out.
        var height: CGFloat = 0, below: CGFloat = 0
        /// A block's opening, waiting for the thread to stop following its end.
        var opening: (() -> Void)?
    }
    /// True from a press on a block with rows after it until the thread has left its end: the end is not followed
    /// meanwhile, so the pressed header holds its line as the block grows below it.
    @State private var loose = false
    /// The window's height, which bounds an open pill's body.
    @State private var window: CGFloat = 800
    @State var loadError: String?
    @State private var received = 0

    /// How many rows a thread draws as it opens, and how many more each View more brings.
    static let page = 40

    private var name: String { threads.name(of: agentId) }
    /// Where the oldest row drawn sits among the rows held: the oldest message drawn, or its day's mark when that is
    /// right above it.
    var oldestIndex: Int {
        guard let rows, let index = rows.firstIndex(where: { $0.id == oldest }) else { return 0 }
        return index > 0 && !rows[index - 1].isMessage ? index - 1 : index
    }
    var history: ThreadHistory? { threads.history[agentId] }
    private var presence: Presence { agents.presence(of: agentId) }
    private var carried: WorkBlock? { drawn?.carried(state: presence.state, held: held) }
    private var live: StatusPillKind? { ThreadFloat.kind(state: presence.state, running: carried?.running == true) }
    private var wake: WorkWake? { carried.flatMap { WorkWake.of($0, in: drawn) } }
    /// The tallest an open pill's body grows before it scrolls: Thaali's min(60% of the window, 480).
    private var limit: CGFloat { min(window * 0.6, 480) }
    /// The height the thread shows between the title and the composer or keyboard, which bounds an open block.
    @State private var room: CGFloat = 600
    /// The thread's search.
    @State var find = ThreadFind()
    /// The message a tapped quote led to, washed for a moment so the eye finds it.
    @State var highlighted: Int?
    /// A message to scroll to once the rows that hold it are drawn.
    @State var pending: Int?
    /// The first unread message of a thread opened with unread messages, where it lands instead of at its end.
    @State private var unread: String?
    @State private var quoted = 0
    /// The message on its way to Hath as the row at the thread's end, under the key Hath's copy will have once known, so
    /// the bubble stays the same view when that copy arrives; nil when none is going or the thread already holds it.
    private var outgoing: ThreadRow? {
        guard let going = draft.outgoing else { return nil }
        let message = DurableMessage(seq: going.seq ?? .max, fromAgentId: nil, toAgentId: agentId, content: going.words, kind: .message, createdAt: going.at)
        let row = ThreadRow.message(.init(message: message, quote: going.quote.map { plainText($0.content) }, blocks: going.blocks))
        return rows?.contains { $0.id == row.id } == true ? nil : row
    }
    /// What reads the newest page again: a reconnect, the agent's work changing, a message in its thread, the owner's send.
    private var newestTriggers: [Int] {
        [threads.connections, agents.workChanges[agentId] ?? 0, threads.messageChanges[agentId] ?? 0, draft.delivered?.seq ?? 0]
    }

    var body: some View {
        Group {
            if let rows {
                thread(rows[oldestIndex...])
            } else {
                VStack(spacing: 0) { top }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(Spacing.x4)
            }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            ThreadFoot(searching: find.searching, search: find.count) { step in
                find.found = ThreadSearch.step(from: find.found, in: find.matches, by: step)
                if let match = find.found { show(match.seq) }
            }
        }
        .modifier(ThreadFinding(find: $find, messages: history?.messages.shown ?? [], draft: draft, blocks: blocks) { show($0) })
        .sensoryFeedback(.arrive, trigger: quoted)
        .onChange(of: oldest) {
            guard let seq = pending else { return }
            pending = nil
            position.scrollTo(id: "m\(seq)", anchor: .center)
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { bar }
        .fileLinks()
        .sensoryFeedback(.touch, trigger: draft.sent)
        .sensoryFeedback(.arrive, trigger: received)
        .task(id: newestTriggers) { await readNewest() }
        .task(id: history) { await build() }
        .onChange(of: scenePhase, initial: true) { threads.front = $1 == .active ? agentId : nil }
        .onDisappear { if threads.front == agentId { threads.front = nil } }
        .onGeometryChange(for: CGFloat.self) { ($0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom).rounded() } action: { window = $0 }
        .onChange(of: carried?.id, initial: true) { old, new in
            held = new
            if old != nil, old != new { liveOpen = false }
        }
        .onChange(of: live, initial: true) { _, now in
            if let now { said = now } else { liveOpen = false }
        }
        .onChange(of: draft.outgoing?.at) { _, sent in
            if sent != nil { withAnimation(reduceMotion ? nil : .default) { position.scrollTo(edge: .bottom) } }
        }
    }

    /// Why the thread could not be read, View more while a page before is left, and the empty thread.
    private var top: some View {
        ThreadTop(agentId: agentId, name: name, history: history, loadError: loadError, held: oldestIndex > 0 || wantsOlder) { older() }
    }

    /// The thread's rows in the system's scroll view, which opens at their end and keeps it as they grow and as the
    /// keyboard and the dock move; the top sits outside the rows' layout, so a page read before lands on a message.
    private func thread(_ rows: ArraySlice<ThreadRow>) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                top
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        switch row {
                        case .day(let date, let first):
                            DayMark(date: date).padding(.top, first ? 0 : ThreadSpacing.gap)
                        case .message(let message):
                            ThreadMessage(row: message, query: find.words, current: find.found?.seq == message.message.seq ? find.found?.at : nil, reveal: { reveal($0, before: message.message.seq) },
                                          reply: { quoted += 1; draft.reply(to: message.message); draft.focusing = true }, details: { details(agentId) }).equatable()
                                .background {
                                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Color.sage.opacity(0.3)).padding(-Spacing.x1)
                                        .opacity(highlighted == message.message.seq ? 1 : 0)
                                }
                                .padding(.top, message.above)
                                .transition(.drift(offset: 6))
                        case .work(let block):
                            if block.id != carried?.id {
                                WorkBlockRow(agentId: agentId, block: block, limit: limit, earlier: history?.isPartial(block) == true ? earlier : nil,
                                             room: room - ThreadSpacing.end - ThreadFloat.height(live, cause: wake != nil),
                                             landing: held == block.id ? PillLanding(word: ThreadFloat.word(said), kind: said) : nil,
                                             hold: row.id == rows.last?.id ? nil : { opening in
                                                 if place.below > 1 { return opening() }
                                                 (place.opening, loose) = (opening, true)
                                                 position.scrollTo(y: place.height - place.fromEnd)
                                             })
                                    .transition(.identity)
                            }
                        }
                    }
                    if case .message(let going)? = outgoing {
                        // Once Hath has it (its seq is known) it reads as sent, though the thread's page has yet to bring it.
                        ThreadMessage(row: going, outgoing: draft.outgoing?.seq != nil ? nil : .init(failure: draft.outgoing?.failure,
                                                                  retry: { draft.retry(threads: threads, files: files, to: agentId) }, edit: { draft.edit() })).equatable()
                            .padding(.top, going.above)
                            .transition(.drift(offset: 6))
                            .id(outgoing?.id)
                    }
                }
                .scrollTargetLayout()
                .dadiAnimation(Motion.arrive, value: draft.outgoing?.at)
            }
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x3)
            .padding(.bottom, ThreadSpacing.end + ThreadFloat.height(live, cause: wake != nil))
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(loose ? nil : .bottom, for: .sizeChanges)
        .onChange(of: loose) { if loose { place.opening?(); place.opening = nil } }
        .scrollPosition($position)
        .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { room = $1 }
        // The scroll asked for once the title's inset is in: before that the pushed view has no real layout and drops it.
        .onScrollGeometryChange(for: Bool.self) { $0.contentInsets.top > 0 } action: { if $1, let unread { position.scrollTo(id: unread, anchor: .top) } }
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height + $0.contentInsets.bottom - $0.visibleRect.maxY > $0.containerSize.height } action: { far = $1 }
        .onScrollGeometryChange(for: [CGFloat].self) { [$0.contentSize.height, $0.contentSize.height - $0.contentOffset.y - $0.contentInsets.top, $0.contentSize.height + $0.contentInsets.bottom - $0.visibleRect.maxY] } action: { was, now in
            (place.height, place.below) = (now[0], now[2])
            if loose, now[2] > 1 { loose = false }
            if place.holding, now[0] != was[0] { return position.scrollTo(y: now[0] - place.fromEnd) }
            if abs(now[1] - place.fromEnd) > 1 { place.holding = false }
            if !place.holding { place.fromEnd = now[1] }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x4)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x4)
            }
        }
        .accessibilityIdentifier("thread-messages")
        .simultaneousGesture(TapGesture().onEnded { liveOpen = false }, isEnabled: liveOpen)
        .overlay(alignment: .bottomTrailing) {
            if far {
                Button {
                    withAnimation(reduceMotion ? nil : .default) { position.scrollTo(edge: .bottom) }
                } label: {
                    Image(systemName: "arrow.down").font(.subheadline.weight(.semibold)).foregroundStyle(.ink).frame(width: 44, height: 44)
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(Spacing.x4)
                .accessibilityLabel("Scroll to newest message")
            }
        }
        .overlay(alignment: .bottom) {
            ThreadFloat(agentId: agentId, presence: presence, carried: carried, wake: wake, open: $liveOpen, lands: held != nil, limit: limit)
        }
    }

    /// Builds the rows of the held history. A message that arrived at the end of a thread already shown fades in and rises
    /// (nothing under Reduce Motion); everything else is simply there. The first build draws the newest page of rows, and
    /// the page View more asked Hath for is drawn as it lands.
    private func build() async {
        guard let history else { return }
        let next = await ThreadRow.build(history.items, agentId: agentId)
        guard !Task.isCancelled else { return }
        let arrived = rows?.isEmpty == false && rows?.last?.id != next.last?.id && next.contains { $0.id == rows?.last?.id }
        if arrived { (place.holding, loose) = (false, false) }
        if arrived, case .message(let newest)? = next.last, !newest.message.fromUser { received += 1 }
        if !next.contains(where: { $0.id == oldest }) { oldest = next.suffix(Self.page).first(where: \.isMessage)?.id }
        if wantsOlder { showOlder(in: next) }
        // A thread opened with unread messages lands on the first of them rather than at its end, or on the oldest row
        // drawn when the unread run began before the page: it never draws more rows to reach one.
        if rows == nil, let summary = threads.threads.first(where: { $0.agentId == agentId }), summary.unread > 0, let readSeq = summary.readSeq,
           let seq = ThreadSearch.firstUnread(in: history.messages.shown, after: readSeq), let index = next.firstIndex(where: { $0.id == "m\(seq)" }) {
            unread = index < (next.firstIndex { $0.id == oldest } ?? 0) ? oldest : next[index].id
        }
        let message = if case .message? = next.last { true } else { false }
        withAnimation(arrived && message && !reduceMotion ? Motion.arrive : nil) { (rows, drawn) = (next, history) }
        draft.settle(held: history.messages.shown.last?.seq)
        if let newest = history.messages.shown.last { await threads.markRead(agentId: agentId, through: newest.seq) }
    }

    /// View more: draws the page of rows before the oldest drawn, reading it from Hath first when none is held.
    private func older() {
        if let rows, oldestIndex > 0 { showOlder(in: rows) } else { wantsOlder = true; Task { await threads.readOlder(agentId: agentId) } }
    }

    /// Draws the page of `rows` before the oldest row drawn, above what is being read, which stays where it is.
    private func showOlder(in rows: [ThreadRow]) {
        guard let index = rows.firstIndex(where: { $0.id == oldest }), index > 0 else { return }
        wantsOlder = false
        place.holding = true
        oldest = rows[max(0, index - Self.page)..<index].first(where: \.isMessage)?.id ?? oldest
    }
}
