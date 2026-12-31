import Foundation
import os

/// The queue behind the browser's changes. A change is applied on screen first and queued here; it is sent in order with bounded
/// backoff, kept on disk so it survives the app ending, and a 404 counts as sent (the tab it was about is gone, which is what was
/// wanted), as does a page report for a tab that has since become something other than a page of a device. Only a change that is refused, or runs out of attempts, is reported, and Retry sends it again.
@MainActor
final class WebOutbox {
    /// Sends before a change is given up on, about a minute of backing off.
    static let maxAttempts = 7

    /// The wait before retry number `attempt` (1, 2, ...): one second, doubling to fifteen.
    nonisolated static func backoff(_ attempt: Int) -> Duration { .seconds(min(1 << max(0, attempt - 1), 15)) }

    /// Whether a failure is the box or the network being out of reach, which retrying can cure. A refusal (a 4xx other than 408
    /// and 429) is final.
    nonisolated static func isTransient(_ error: Error) -> Bool {
        guard let error = error as? ServiceError else { return true }
        return error.status >= 500 || error.status == 408 || error.status == 429 || error.status == 0
    }

    /// Whether the box refused a page report because its tab is no longer a page of a device: the tab was made a file, a
    /// terminal or a page on the box in place, from another device, so there is nothing left to tell.
    nonisolated static func isOutdated(_ change: WebChange, _ error: ServiceError) -> Bool {
        guard case .local = change else { return false }
        return error.status == 409 && ["tab_not_local", "tab_not_web"].contains(error.type)
    }

    private struct Entry {
        let id = UUID()
        var change: WebChange
        var attempts = 0
        var failed: String?
    }

    private struct Saved: Codable {
        let changes: [WebChange]
    }

    private var entries: [Entry] = []
    private var running = false
    private var inFlight: UUID?
    private let file: URL?
    private let send: (WebChange) async throws -> Void
    private let sleep: (Duration) async -> Void
    private let log = Logger(subsystem: "Khisso", category: "WebOutbox")

    /// Hears every change to the queue.
    var onChange: (() -> Void)?
    /// Hears that nothing is left to send (what gave up stays queued for Retry).
    var onSettled: (() -> Void)?
    /// Hears that a send failed for want of the box and will be tried again.
    var onRetrying: (() -> Void)?
    /// Hears a change that was refused or ran out of attempts, by what it is called.
    var onFailed: ((String, Error) -> Void)?

    /// - Parameters:
    ///   - file: where the queue is kept between runs; nil keeps it in memory only.
    ///   - send: delivers one change; throws a `ServiceError` for a refusal.
    ///   - sleep: the wait between attempts.
    init(file: URL?, send: @escaping (WebChange) async throws -> Void, sleep: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) }) {
        (self.file, self.send, self.sleep) = (file, send, sleep)
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            entries = saved.changes.map { Entry(change: $0) }
        }
    }

    /// Starts sending what a previous run left.
    func resume() { if !entries.isEmpty { run() } }

    /// The changes the screen shows applied: everything waiting or being sent, and, of what gave up, only a tab or workspace the
    /// person just made, which would otherwise vanish and waits for Retry or Discard.
    var shown: [WebChange] {
        entries.compactMap { entry in
            guard entry.failed != nil else { return entry.change }
            switch entry.change {
            case .create, .newWorkspace: return entry.change
            default: return nil
            }
        }
    }

    /// How many changes still wait to be sent.
    var waiting: Int { entries.filter { $0.failed == nil }.count }

    /// The temporary ids of workspace creates that gave up.
    var failedWorkspaces: Set<String> {
        Set(entries.compactMap { entry in
            if entry.failed != nil, case .newWorkspace(let id, _) = entry.change { id } else { nil }
        })
    }

    /// What the first change that gave up is called; nil while none has.
    var failedLabel: String? { entries.first { $0.failed != nil }?.change.label }

    /// Queues `change`. A patch or a page report for a tab that already has one waiting is merged into it, so a quick run of
    /// navigations is one request; deleting a tab whose create has not left leaves nothing to tell the box.
    func enqueue(_ change: WebChange) {
        if case .delete(let id) = change, dropUnsent(id) {
            changed()
            return
        }
        if let at = entries.firstIndex(where: { $0.failed == nil && $0.attempts == 0 && $0.id != inFlight && $0.change.tab == change.tab && Self.merges($0.change, change) }) {
            entries[at].change = Self.merged(entries[at].change, change)
        } else {
            entries.append(Entry(change: change))
        }
        changed()
        run()
    }

    /// Takes a queued delete back before it was sent (Undo). True when it was still waiting.
    func cancelDelete(_ id: String) -> Bool {
        guard let at = entries.firstIndex(where: { $0.id != inFlight && $0.attempts == 0 && $0.change == .delete(id: id) }) else { return false }
        entries.remove(at: at)
        changed()
        return true
    }

    /// Drops a workspace create that gave up or has not left (a row's Discard).
    func discard(workspace id: String) {
        entries.removeAll { entry in
            if case .newWorkspace(let made, _) = entry.change { made == id && entry.id != inFlight } else { false }
        }
        changed()
    }

    /// Tries again what gave up.
    func retry() {
        for at in entries.indices { entries[at].failed = nil; entries[at].attempts = 0 }
        changed()
        run()
    }

    private static func merges(_ a: WebChange, _ b: WebChange) -> Bool {
        switch (a, b) {
        case (.patch, .patch), (.local, .local): true
        default: false
        }
    }

    private static func merged(_ a: WebChange, _ b: WebChange) -> WebChange {
        switch (a, b) {
        case (.patch(let id, let old), .patch(_, let new)):
            .patch(id: id, WebTabPatch(pinned: new.pinned ?? old.pinned, pinnedUrl: new.pinnedUrl ?? old.pinnedUrl))
        case (.local(let id, let old), .local(_, let new)):
            .local(id: id, WebLocalReport(url: new.url ?? old.url, title: new.title ?? old.title, canBack: new.canBack ?? old.canBack, canForward: new.canForward ?? old.canForward, loading: new.loading ?? old.loading))
        default: b
        }
    }

    /// A delete of a tab whose create has not been sent leaves nothing to tell the box: the create and everything queued after it
    /// for that tab go. False when the create is on its way (the delete then follows it) or was never queued.
    private func dropUnsent(_ id: String) -> Bool {
        guard let creating = entries.firstIndex(where: { if case .create(let made, _, _, _, _, _, _) = $0.change { made == id } else { false } }),
              entries[creating].id != inFlight else { return false }
        entries.removeAll { $0.change.tab == id }
        return true
    }

    private func changed() {
        if let file {
            do {
                let data = try JSONEncoder().encode(Saved(changes: entries.map(\.change)))
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
            } catch {
                log.error("web_outbox_write_failed \(error.localizedDescription, privacy: .public)")
            }
        }
        onChange?()
    }

    private func run() {
        guard !running else { return }
        running = true
        Task {
            defer { running = false }
            while let at = entries.firstIndex(where: { $0.failed == nil }) {
                let entry = entries[at]
                inFlight = entry.id
                do {
                    try await send(entry.change)
                } catch let error as ServiceError where error.status == 404 || Self.isOutdated(entry.change, error) {
                    log.info("web_outbox_gone \(entry.change.label, privacy: .public)")
                } catch {
                    inFlight = nil
                    guard let now = entries.firstIndex(where: { $0.id == entry.id }) else { continue }
                    entries[now].attempts += 1
                    if !Self.isTransient(error) || entries[now].attempts >= Self.maxAttempts {
                        entries[now].failed = error.localizedDescription
                        entries.append(entries.remove(at: now))
                        log.error("web_outbox_failed \(entry.change.label, privacy: .public) \(error.localizedDescription, privacy: .public)")
                        changed()
                        onFailed?(entry.change.label, error)
                    } else {
                        changed()
                        onRetrying?()
                        await sleep(Self.backoff(entries[now].attempts))
                    }
                    continue
                }
                inFlight = nil
                entries.removeAll { $0.id == entry.id }
                changed()
            }
            onSettled?()
        }
    }
}
