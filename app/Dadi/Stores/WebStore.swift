import Foundation
import os

/// The browser's tree as System's Browser section and the workspace popover share it: the owner's workspaces with their pinned and
/// unpinned tabs, and the agents' live workspaces, and the pages lit on this phone this run (one WebKit page per tab). Nas announces changes on its event stream; each announcement, coalesced to one read every few seconds,
/// reads the tree again, so a tab another device opened or a helper navigated shows without a refresh. The phone's own changes
/// (a tab opened, pinned, deleted, a page's address) show at once and reach Nas through the outbox, so the tree shown is what the
/// box last said with those laid on top.
@MainActor
@Observable
final class WebStore {
    /// The least time between two reads the event stream triggers.
    static let coalesce: Duration = .seconds(2)

    let nas: NasClient
    private let chaavi: ChaaviClient
    /// Where a change to a tab or workspace is recorded for a shake to take back; nil records nothing.
    let undo: UndoLedger?
    private let vault: VaultLock
    private var icons: [String: Data] = [:]
    private var missingIcons: Set<String> = []
    private var pending: Task<Void, Never>?
    var reporting: [String: Task<Void, Never>] = [:]

    private static let waitingLight = "web.waiting"
    private static let outboxNotice = "web.outbox"

    /// The tree as the box last said it, before the phone's own waiting changes are laid on it.
    private var served: WebTree?
    /// The tree to show: `served` with the outbox's waiting changes applied; nil until the first read answers.
    private(set) var tree: WebTree?
    /// Why the last read failed; nil while it succeeds.
    private(set) var problem: String?
    /// The HTTP status of the failed read, when the box answered with one.
    private(set) var problemStatus: Int?
    /// When the shown tree was read.
    private(set) var lastRead: Date?
    /// Why a write that waits for the box (a workspace or folder renamed or deleted, a tab moved) failed, until the page that shows it clears it.
    var writeProblem: String?
    /// How long a notice stays.
    static let noticeWindow: Duration = .seconds(6)

    /// The pages lit this run by tab id: a pointer becomes a page only when it is tapped, and stays one until its tab is unloaded.
    var pages: [String: WebPageController] = [:]
    /// What the popover's foot says now (a pin updated); nil otherwise. Changes waiting on the box say so in
    /// `foot`.
    var notice: WebNotice?
    /// The tab a link opened, which the popover brings to the front and then takes.
    var foreground: String?
    /// How many times the outbox's queue has changed, which `foot` reads so the line follows it.
    private(set) var queueChanges = 0
    /// Whether a change is being retried because the box is out of reach.
    private(set) var reconnecting = false
    var forgetNotice: Task<Void, Never>?
    /// The queue of the phone's own changes on their way to the box.
    @ObservationIgnored private(set) var outbox: WebOutbox!

    /// Where the outbox is kept between runs.
    static var outboxFile: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appending(path: "web-outbox.json")
    }

    /// - Parameters:
    ///   - nas: the client.
    ///   - chaavi: where the logins a page fill uses are read, after `vault` confirms the owner.
    ///   - outbox: where changes waiting for the box are kept across runs; nil keeps them in memory.
    ///   - undo: the app's undo ledger.
    init(nas: NasClient, chaavi: ChaaviClient, vault: VaultLock, outbox file: URL? = nil, undo: UndoLedger? = nil) {
        self.nas = nas
        self.chaavi = chaavi
        self.vault = vault
        self.undo = undo
        outbox = WebOutbox(file: file) { [unowned self] in try await deliver($0) }
        outbox.onChange = { [unowned self] in refresh() }
        outbox.onRetrying = { [unowned self] in
            reconnecting = true
            Health.shared.set(.init(key: Self.waitingLight, symbol: "tray.and.arrow.up", label: "Browser changes waiting", detail: "The box is out of reach. Your changes are kept and will be sent."))
        }
        outbox.onSettled = { [unowned self] in
            reconnecting = false
            Health.shared.clear(Self.waitingLight)
            if outbox.failedLabel == nil { LocalNotice.clear(key: Self.outboxNotice) }
            Task { await load() }
        }
        outbox.onFailed = { [unowned self] label, error in
            reconnecting = false
            Health.shared.clear(Self.waitingLight)
            LocalNotice.post(key: Self.outboxNotice, title: "Couldn’t \(label)", body: error.localizedDescription)
        }
        outbox.resume()
    }

    /// The tabs `area` holds, in the order its strip is swiped; empty before the tree is read.
    func tabs(in area: WebArea) -> [WebTab] { tree?.strip(of: area) ?? [] }

    /// Every tab `area` lists, of every kind, in the list's order.
    func shown(in area: WebArea) -> [WebTab] { tree?.shown(in: area) ?? [] }

    /// `tab` as the tree holds it now (its pin follows the menu), else `tab` itself.
    func current(_ tab: WebTab) -> WebTab { tree?.tabs.first { $0.id == tab.id } ?? tab }

    /// The ids of the tabs whose page is loaded on this phone: a live web view in memory whose page has committed. Nothing from Nas
    /// says so, and nothing survives a relaunch, an eviction by iOS or an unload.
    var loadedIds: Set<String> { Set(pages.filter { $0.value.committed }.keys) }

    /// Whether `tab`'s page is loaded on this phone (see `loadedIds`). An agent's tab is a stream, never loaded here.
    func isLoaded(_ tab: WebTab) -> Bool { !tab.isBlank && pages[tab.id]?.committed == true }

    /// The line the popover's foot shows: a write the box refused or did not get, else a notice, else a change that gave up
    /// (with Retry), else that changes wait for the box.
    var foot: WebNotice? {
        _ = queueChanges
        if let writeProblem { return WebNotice(message: writeProblem, action: nil) }
        if let notice { return notice }
        if let failed = outbox.failedLabel { return WebNotice(message: "Couldn't \(failed).", action: .retry) }
        if reconnecting { return WebNotice(message: "Reconnecting. Your changes are kept.", action: nil) }
        return nil
    }

    /// Shows `served` with the waiting changes applied.
    private func refresh() {
        tree = served?.applying(outbox.shown)
        queueChanges += 1
    }

    /// Replaces the tree the box said, laying the waiting changes on it.
    func serve(_ next: WebTree?) {
        served = next
        refresh()
    }

    /// The tree the box said, for a change that has reached it to be written into.
    var servedTree: WebTree? { served }

    /// Signposts around the browser's list build and page open, for Instruments (subsystem Khisso, category Web).
    static let signposter = OSSignposter(subsystem: "Khisso", category: "Web")

    /// Reads the tree; a failed read keeps the last one and says why.
    func load() async {
        let span = Self.signposter.beginInterval("web tree")
        defer { Self.signposter.endInterval("web tree", span) }
        do {
            let read = try await nas.webTree()
            let gone = Set(served?.workspaces.map(\.id) ?? []).subtracting(read.workspaces.map(\.id)).filter { !$0.hasPrefix(WebWorkspace.pendingPrefix) }
            serve(read)
            for id in gone { await forget(workspace: id) }
            unlight(read)
            problem = nil
            problemStatus = nil
            lastRead = .now
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
            problemStatus = (error as? ServiceError)?.status
        }
    }

    /// Lets go of the pages of tabs that are no longer pages of this phone in the tree the box just said: a tab can be
    /// made a file, a terminal or a page on the box in place, under the same id, from another device. What was still
    /// to be reported of such a page is dropped with it.
    private func unlight(_ read: WebTree) {
        for tab in read.tabs where pages[tab.id] != nil && !(tab.isWeb && tab.place == .local) {
            reporting[tab.id]?.cancel()
            reporting[tab.id] = nil
            drop(tab.id)
        }
    }

    /// Follows Nas's change stream until cancelled.
    func follow() async {
        await ReconnectingStream(name: "Nas web", open: nas.changes).run(connected: { await load() }, received: { _ in readSoon() })
    }

    /// Reads the tree once `coalesce` has passed, however many announcements arrive meanwhile.
    private func readSoon() {
        guard pending == nil else { return }
        pending = Task {
            try? await Task.sleep(for: Self.coalesce)
            await load()
            pending = nil
        }
    }

    /// The icon Nas holds for `tab`, from the device's memory once read; nil while it has none, and for an icon that cannot be read.
    func icon(of tab: WebTab) async -> Data? {
        guard let path = tab.faviconUrl, !missingIcons.contains(path) else { return nil }
        if let held = icons[path] { return held }
        do {
            let data = try await nas.favicon(path: path)
            icons[path] = data
            return data
        } catch {
            if (error as? ServiceError)?.status == 404 { missingIcons.insert(path) }
            return nil
        }
    }

    /// The live picture of a tab on the box.
    func stream(_ tab: String, profile: StreamProfile) async throws -> URLSession.AsyncBytes { try await nas.tabStream(tab, profile: profile) }

    /// Interrupts the helper working on a tab: it stops after the action it is in. A helper that already finished is not an error.
    func interrupt(_ driving: WebDriving) async -> String? {
        do {
            _ = try await LocalNotice.watching("web.interrupt", "Couldn’t interrupt the helper", unless: { ($0 as? ServiceError)?.status == 409 }) { try await nas.interrupt(route: driving.route) }
            await load()
            return nil
        } catch let error as ServiceError where error.status == 409 {
            await load()
            return nil
        } catch {
            return "The helper was not interrupted: \(error.localizedDescription)"
        }
    }

    /// Sends pointer and keyboard events into a tab on the box.
    func send(_ events: [WebInputEvent], to tab: String) async throws { try await nas.sendInput(events, to: tab) }

    /// The vault's logins that fit `field` on its page, closest first: for a code, those that hold a one-time code. Face ID first.
    func logins(for field: WebField) async throws -> [ChaaviItem] {
        let logins = try await LocalNotice.watching("web.fill", "Couldn’t read your logins") {
            try await vault.unlock()
            return try await chaavi.items().filter { $0.type == "login" && ($0.login?.hasPassword == true || $0.login?.hasTotp == true) }
        }
        let fits = AutofillMatch.order(logins, for: [field.host]).matches
        return field.kind == .code ? fits.filter { $0.login?.hasTotp == true } : fits.filter { $0.login?.hasPassword == true }
    }

    /// What to put in the page for `item`: its username and password, or its current one-time code.
    func values(of item: ChaaviItem, for field: WebField) async throws -> WebFillValues {
        if field.kind == .code { return WebFillValues(kind: .code, code: try await chaavi.totp(of: item.id).code) }
        let login = try await chaavi.login(of: item.id)
        return WebFillValues(kind: field.kind, username: login.username, password: login.password)
    }
}
