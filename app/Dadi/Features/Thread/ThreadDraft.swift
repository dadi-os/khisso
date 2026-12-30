import SwiftUI

/// What the composer holds for one agent: the words, the staged files, the message being quoted
/// and the message on its way to Hath. The composer writes into it while that agent's thread is open and the thread reads it,
/// so the draft survives the thread being closed and opened again.
@MainActor
@Observable
final class ThreadDraft {
    var text = ""
    var files: [DraftFile] = []
    /// The message being replied to, quoted ahead of the reply.
    var quote: DurableMessage?
    /// Whether the composer's field has the keyboard. The thread asks for the keyboard (a reply starts one)
    /// and puts it away through this.
    var focusing = false
    /// The message on its way to Hath, which the thread shows at its end at once; it stays, saying why, when the send
    /// failed, and until the thread holds Hath's copy when it did not.
    private(set) var outgoing: Outgoing?
    /// True while the message is with Hath.
    private(set) var sending = false
    /// The message Hath last accepted, for the thread to show.
    private(set) var delivered: DurableMessage?
    /// Counts accepted sends, for the thread's haptic.
    private(set) var sent = 0
    /// Whether there is something to send and nothing already going.
    var canSend: Bool { Self.canSend(text: text, files: files.count, sending: sending || outgoing != nil) }

    /// Whether `text` or `files` give a message to send while nothing is `sending`.
    nonisolated static func canSend(text: String, files: Int, sending: Bool) -> Bool {
        Composer<EmptyView>.canSend(text: text, files: files, sending: sending)
    }

    /// Quotes `message` ahead of the reply.
    func reply(to message: DurableMessage) {
        quote = message
    }

    /// A message the owner sent that the thread does not hold yet.
    struct Outgoing: Equatable {
        /// His words, and the message they quote.
        let words: String
        let quote: DurableMessage?
        let at: Date
        /// The words parsed, for the thread's bubble.
        let blocks: [MessageBlock]
        /// Why Hath did not take it, when it did not.
        var failure: String?
        /// Hath's seq for it once accepted; the thread lets the bubble go when it holds that message.
        var seq: Int?
    }

    /// Sends what the composer holds to `agentId`: the words leave the composer for the thread's end at once
    /// (`outgoing`), the staged files are uploaded to the month's Inbox through `store`, and Hath gets one link per file and
    /// the words. A failure keeps the bubble, saying why, and every file with its own state; `retry` sends it again
    /// (skipping the files already on the box) and `edit` takes the words back.
    func send(threads: ThreadsStore, files store: FilesStore, to agentId: String) {
        guard canSend else { return }
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        outgoing = Outgoing(words: words, quote: quote, at: .now, blocks: MessageBlock.parse(words, breaks: true))
        text = ""
        quote = nil
        deliver(threads: threads, files: store, to: agentId)
    }

    /// Sends the message that failed again.
    func retry(threads: ThreadsStore, files store: FilesStore, to agentId: String) {
        guard outgoing?.failure != nil, !sending else { return }
        outgoing?.failure = nil
        deliver(threads: threads, files: store, to: agentId)
    }

    /// Takes the message that failed back into the composer.
    func edit() {
        guard let failed = outgoing, failed.failure != nil else { return }
        (text, quote, outgoing) = (failed.words, failed.quote, nil)
        focusing = true
    }

    /// Lets the outgoing bubble go once the thread holds a message at or past Hath's seq for it.
    func settle(held newest: Int?) {
        if let seq = outgoing?.seq, let newest, newest >= seq { outgoing = nil }
    }

    private func deliver(threads: ThreadsStore, files store: FilesStore, to agentId: String) {
        guard let outgoing else { return }
        let typed = outgoing.quote.map { QuoteCard.blockquote(plainText($0.content)) + outgoing.words } ?? outgoing.words
        sending = true
        Task {
            defer { sending = false }
            do {
                let paths = try await store.uploadToInbox(files) { files.setUpload($0, $1) }
                let reply = try await threads.send(Inbox.message(paths: paths, typed: typed), to: agentId)
                files.forEach { $0.discard() }
                files = []
                sent += 1
                self.outgoing?.seq = reply.seq
                delivered = DurableMessage(seq: reply.seq, fromAgentId: nil, toAgentId: agentId, content: reply.content, kind: .message, createdAt: reply.createdAt)
            } catch {
                self.outgoing?.failure = error.localizedDescription
            }
        }
    }
}

/// The drafts of every thread, one per agent, kept while the person moves between pages.
@MainActor
final class ThreadDrafts {
    private var drafts: [String: ThreadDraft] = [:]

    /// `agentId`'s draft, made on first use.
    func draft(for agentId: String) -> ThreadDraft {
        if let existing = drafts[agentId] { return existing }
        let made = ThreadDraft()
        drafts[agentId] = made
        return made
    }
}
