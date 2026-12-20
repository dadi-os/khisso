import Foundation
import os

/// The browser's tree as System's Browser section and the workspace popover share it: Ankur's workspaces with their pinned and
/// unpinned tabs, and the agents' live workspaces, and the pages lit on this phone this run (one WebKit page per tab). Nas announces changes on its event stream; each announcement, coalesced to one read every few seconds,
/// reads the tree again, so a tab another device opened or a helper navigated shows without a refresh.
@MainActor
@Observable
final class WebStore {
    /// The least time between two reads the event stream triggers.
    static let coalesce: Duration = .seconds(2)

    private let nas: NasClient
    private let chaavi: ChaaviClient
    private let vault: VaultLock
    private var icons: [String: Data] = [:]
    private var missingIcons: Set<String> = []
    private var pending: Task<Void, Never>?
    private var reporting: [String: Task<Void, Never>] = [:]

    /// The tree as last read; nil until the first read answers.
    private(set) var tree: WebTree?
    /// Why the last read failed; nil while it succeeds.
    private(set) var problem: String?
    /// The HTTP status of the failed read, when the box answered with one.
    private(set) var problemStatus: Int?
    /// When the shown tree was read.
    private(set) var lastRead: Date?
    /// Why the last write (an open, a page report, a pin, a removal) failed, until the page that shows it clears it.
    var writeProblem: String?
    /// How long a deleted tab can be brought back.
    static let undoWindow: Duration = .seconds(6)

    /// The pages lit this run by tab id: a pointer becomes a page only when it is tapped, and stays one until its tab is closed.
    private(set) var pages: [String: WebPageController] = [:]
    /// The tab just deleted, for the few seconds Undo is offered; nil otherwise.
    private(set) var deletion: WebDeletion?
    /// The tab a link opened, which the popover brings to the front and then takes.
    private(set) var foreground: String?
    private var forgetDeletion: Task<Void, Never>?

    /// - Parameters:
    ///   - nas: the client.
    ///   - chaavi: where the logins a page fill uses are read, after `vault` confirms Ankur.
    init(nas: NasClient, chaavi: ChaaviClient, vault: VaultLock) {
        self.nas = nas
        self.chaavi = chaavi
        self.vault = vault
    }

    /// The tabs `area` holds, in the order its strip is swiped; empty before the tree is read.
    func tabs(in area: WebArea) -> [WebTab] { tree?.strip(of: area) ?? [] }

    /// `tab` as the tree holds it now (its pin follows the menu), else `tab` itself.
    func current(_ tab: WebTab) -> WebTab { tree?.tabs.first { $0.id == tab.id } ?? tab }

    /// The ids of the tabs whose page is loaded on this phone: a live web view in memory whose page has committed. Nothing from Nas
    /// says so, and nothing survives a relaunch, an eviction by iOS or a close.
    var loadedIds: Set<String> { Set(pages.filter { $0.value.committed }.keys) }

    /// Whether `tab`'s page is loaded on this phone (see `loadedIds`). An agent's tab is a stream, never loaded here.
    func isLoaded(_ tab: WebTab) -> Bool { !tab.isBlank && pages[tab.id]?.committed == true }

    /// Signposts around the browser's list build and page open, for Instruments (subsystem Khisso, category Web).
    static let signposter = OSSignposter(subsystem: "Khisso", category: "Web")

    /// Reads the tree; a failed read keeps the last one and says why.
    func load() async {
        let span = Self.signposter.beginInterval("web tree")
        defer { Self.signposter.endInterval("web tree", span) }
        do {
            tree = try await nas.webTree()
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

    /// Tells Nas this device opened `tab`, which restarts its 36 hours.
    func opened(_ tab: WebTab) async {
        do { _ = try await nas.opened(tab.id) } catch { writeProblem = "Couldn't record the open: \(error.localizedDescription)" }
    }

    /// Records what `tab`'s page shows, once the page has been still for a second, so a quick run of redirects is one write.
    func report(_ tab: WebTab, _ state: WebPageState) {
        reporting[tab.id]?.cancel()
        reporting[tab.id] = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let report = WebLocalReport(url: state.url?.absoluteString, title: state.title.isEmpty ? nil : state.title, canBack: state.canGoBack, canForward: state.canGoForward, loading: false)
            do { _ = try await nas.reportLocal(tab.id, report) } catch { writeProblem = "Couldn't record the page: \(error.localizedDescription)" }
        }
    }

    /// Makes a pointer at `address` in `space` and returns it; nil says why in `writeProblem`.
    func createTab(in space: WebWorkspace, address: URL) async -> WebTab? {
        do {
            let tab = try await nas.createLocalTab(in: space.id, url: address.absoluteString)
            await load()
            return tab
        } catch {
            writeProblem = "Couldn't make the tab: \(error.localizedDescription)"
            return nil
        }
    }

    /// Pins or unpins `tab`.
    func setPinned(_ tab: WebTab, _ pinned: Bool) async { await write(tab, WebTabPatch(pinned: pinned)) }

    /// Closes a loaded tab: its page is unloaded and the tab stays, as a pointer (a pinned one opens again at its pinned address).
    func close(_ tab: WebTab) { drop(tab.id) }

    /// Lets go of the live web view of tab `id`, so the page is unloaded and its memory is released.
    private func drop(_ id: String) {
        pages[id]?.unload()
        pages[id] = nil
    }

    /// Deletes a pointer on Nas and keeps it in `deletion` for six seconds, which `undoDelete` can bring back; false (with
    /// `writeProblem` saying why) when Nas refused. Its web view, if one never committed, is let go.
    @discardableResult
    func delete(_ tab: WebTab) async -> Bool {
        do {
            try await nas.removeTab(tab.id)
            drop(tab.id)
            reporting[tab.id]?.cancel()
            reporting[tab.id] = nil
            await load()
            let gone = WebDeletion(workspaceId: tab.workspaceId, url: tab.startAddress ?? tab.url ?? "about:blank", title: tab.heading, pinned: tab.pinned)
            deletion = gone
            forgetDeletion = Task {
                try? await Task.sleep(for: Self.undoWindow)
                if !Task.isCancelled, deletion == gone { deletion = nil }
            }
            return true
        } catch {
            writeProblem = "Couldn't delete the tab: \(error.localizedDescription)"
            return false
        }
    }

    /// Makes the last deleted tab again in its workspace (pinned again when it was).
    func undoDelete() async {
        guard let gone = deletion else { return }
        forgetDeletion?.cancel()
        deletion = nil
        do {
            let made = try await nas.createLocalTab(in: gone.workspaceId, url: gone.url, title: gone.title)
            if gone.pinned { try await nas.setTab(made.id, WebTabPatch(pinned: true)) }
            await load()
        } catch {
            writeProblem = "Couldn't bring the tab back: \(error.localizedDescription)"
        }
    }

    /// Opens a link a page asked for in a new tab of the same workspace, right after `tab` (first among the unpinned when `tab` is
    /// pinned), lights it and brings it to the front by naming it in `foreground`.
    func openLinked(_ url: URL, from tab: WebTab) async {
        let now = current(tab)
        do {
            let made = try await nas.createLocalTab(in: now.workspaceId, url: url.absoluteString, after: now.pinned ? "" : now.id)
            await load()
            _ = await light(made)
            foreground = made.id
        } catch {
            writeProblem = "Couldn't open the link: \(error.localizedDescription)"
        }
    }

    /// Takes the tab a link opened, once the popover has switched to it.
    func takeForeground() { foreground = nil }

    /// Lights `tab`: makes its page in the workspace's own data store (cookies and local data stay on this phone between runs),
    /// loads it, and tells Nas it was opened. A pinned tab opens at the address it was pinned at when Nas holds one. A page
    /// already lit is returned as it is, so a tab is one page for the run.
    func light(_ tab: WebTab) async -> WebPageController {
        if let held = pages[tab.id] { return held }
        let page = WebPageController(space: tab.workspaceId, start: tab.startAddress.flatMap(URL.init(string:)) ?? URL(string: "about:blank")!)
        page.onChange = { [weak self] state in self?.report(tab, state) }
        page.onTerminate = { [weak self] in self?.drop(tab.id) }
        page.onNewWindow = { [weak self] url in Task { await self?.openLinked(url, from: tab) } }
        pages[tab.id] = page
        page.start()
        await opened(tab)
        return page
    }

    private func write(_ tab: WebTab, _ patch: WebTabPatch) async {
        do { try await nas.setTab(tab.id, patch); await load() } catch { writeProblem = "Couldn't change the tab: \(error.localizedDescription)" }
    }

    /// The live picture of a tab on the box.
    func stream(_ tab: String, profile: StreamProfile) async throws -> URLSession.AsyncBytes { try await nas.tabStream(tab, profile: profile) }

    /// Interrupts the helper working on a tab: it stops after the action it is in. A helper that already finished is not an error.
    func interrupt(_ driving: WebDriving) async -> String? {
        do {
            _ = try await nas.interrupt(route: "browser/\(driving.run)")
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
        try await vault.unlock()
        let logins = try await chaavi.items().filter { $0.type == "login" && ($0.login?.hasPassword == true || $0.login?.hasTotp == true) }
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
