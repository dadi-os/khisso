import SwiftUI

extension ThreadView {
    /// The bar: the routing mark while Dadi routes, the health lights, search, and the agent's name, which opens its sheet.
    @ToolbarContentBuilder
    var bar: some ToolbarContent {
        if threads.routing {
            ToolbarItem(placement: .topBarTrailing) { DadiMark(size: 26, active: true) }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) { HealthLights(notes: false) }
            .sharedBackgroundVisibility(.hidden)
        DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
        ToolbarItem(placement: .principal) {
            ThreadHeader(agentId: agentId, open: { details(agentId) })
        }
        .sharedBackgroundVisibility(.hidden)
    }

    /// Scrolls to the message `seq`, in the middle of the view; when it is held but older than the rows drawn, they are
    /// drawn first and the scroll follows them.
    func show(_ seq: Int) {
        guard let rows, let index = rows.firstIndex(where: { $0.id == "m\(seq)" }) else { return }
        if index < oldestIndex {
            pending = seq
            oldest = rows[index].id
        } else {
            withAnimation(reduceMotion ? nil : Motion.settle) { position.scrollTo(id: "m\(seq)", anchor: .center) }
        }
    }

    /// A message's parsed words: the blocks its row draws, read from the cache or parsed now.
    func blocks(_ message: DurableMessage) -> [MessageBlock] {
        let text = ThreadRow.parts(message).text
        return MessageCache.shared.blocks("\(agentId)/\(message.seq)", text) ?? MessageBlock.parse(text, breaks: message.fromUser)
    }

    /// Goes to the message `quote` was taken from, the nearest one before `seq`, and washes it for a moment; nothing when
    /// that message is not in the held history.
    func reveal(_ quote: String, before seq: Int) {
        let opening = quote.hasSuffix("\u{2026}") ? String(quote.dropLast()) : quote
        guard let original = history?.messages.shown.last(where: { $0.seq < seq && plainText($0.content).hasPrefix(opening) }) else { return }
        show(original.seq)
        withAnimation(Motion.settle) { highlighted = original.seq } completion: {
            withAnimation(Motion.settle.delay(1.2)) { highlighted = nil }
        }
    }

    /// The cut-off oldest block's earlier steps: being read, or a button to read them.
    var earlier: WorkBody.Earlier {
        WorkBody.Earlier(loading: threads.readingOlder.contains(agentId), error: threads.olderErrors[agentId]) { Task { await threads.readOlder(agentId: agentId) } }
    }

    /// Reads the newest page and merges it in and sets the live thought from its running block's call in flight. Drawing
    /// what it brought (`build`) marks the thread read.
    func readNewest() async {
        do {
            guard let page = try await threads.readNewest(agentId: agentId) else { return }
            agents.seedThought(agentId: agentId, inFlight: page.running?.inFlight)
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }
}
