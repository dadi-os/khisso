import CryptoKit
import Foundation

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
    private var syncKey: SymmetricKey?
    private var icons: [String: Data] = [:]
    private var missingIcons: Set<String> = []
    private var pending: Task<Void, Never>?
    private var reporting: [String: Task<Void, Never>] = [:]
    /// What was last saved to Nas for each lit tab's space, so a page that changed nothing saves nothing.
    private var saved: [String: WebSignIn] = [:]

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
    /// The pages lit this run by tab id: a pointer becomes a page only when it is tapped, and stays one until its tab is closed.
    private(set) var pages: [String: WebPageController] = [:]

    /// Why sign-in sync is not working, in words; nil while it is. Never a blocking alert: pages open signed out.
    private(set) var syncStatus: String?

    /// - Parameters:
    ///   - nas: the client.
    ///   - chaavi: where the sign-in key's secret is read, after `vault` confirms Ankur.
    init(nas: NasClient, chaavi: ChaaviClient, vault: VaultLock) {
        self.nas = nas
        self.chaavi = chaavi
        self.vault = vault
    }

    /// The tabs `area` holds, in the order its strip is swiped; empty before the tree is read.
    func tabs(in area: WebArea) -> [WebTab] { tree?.strip(of: area) ?? [] }

    /// `tab` as the tree holds it now (its pin follows the menu), else `tab` itself.
    func current(_ tab: WebTab) -> WebTab { tree?.tabs.first { $0.id == tab.id } ?? tab }

    /// Whether the pointer has been lit on this phone this run. An agent's tab is a stream, never lit.
    func isLit(_ tab: WebTab) -> Bool { pages[tab.id] != nil }

    /// Reads the tree; a failed read keeps the last one and says why.
    func load() async {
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

    /// Closes the tab on Nas and drops its page; false (with `writeProblem` saying why) when Nas refused.
    @discardableResult
    func close(_ tab: WebTab) async -> Bool {
        do {
            try await nas.removeTab(tab.id)
            pages[tab.id] = nil
            reporting[tab.id]?.cancel()
            reporting[tab.id] = nil
            await load()
            return true
        } catch {
            writeProblem = "Couldn't close the tab: \(error.localizedDescription)"
            return false
        }
    }

    /// Lights `tab`: reads its space's saved sign-ins (Face ID the first time), makes its page in the space's data store, loads
    /// it, and tells Nas it was opened. A page already lit is returned as it is, so a tab is one page for the run.
    func light(_ tab: WebTab) async -> WebPageController {
        if let held = pages[tab.id] { return held }
        let signIn = await signIn(for: tab.workspaceId)
        if let held = pages[tab.id] { return held }
        let page = WebPageController(space: tab.workspaceId, start: tab.url.flatMap(URL.init(string:)) ?? URL(string: "about:blank")!, signIn: signIn)
        page.onChange = { [weak self] state in self?.report(tab, state) }
        pages[tab.id] = page
        saved[tab.id] = signIn
        await page.start()
        await opened(tab)
        return page
    }

    /// Saves each lit page's sign-ins that changed since they were last saved; called when the popover goes, when the app
    /// leaves the foreground and every three minutes while a page shows.
    func saveSignIns() async {
        for (id, page) in pages {
            guard let space = tree?.tabs.first(where: { $0.id == id })?.workspaceId else { continue }
            let now = await page.signInState()
            guard now != saved[id] else { continue }
            await save(now, for: space)
            saved[id] = now
        }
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

    /// Forgets the sign-in key, so the next use asks for Face ID again.
    func lockSignIn() { syncKey = nil }

    /// The key every device derives from the Chaavi login `dadi-browser-sync`, read once Face ID has confirmed Ankur and held
    /// in memory only. This device never creates the login (two devices creating it at once would make two keys).
    private func signInKey() async throws -> SymmetricKey {
        if let syncKey { return syncKey }
        try await vault.unlock()
        let items = try await chaavi.items().filter { $0.type == "login" && $0.name == "dadi-browser-sync" }.sorted { $0.id < $1.id }
        guard let item = items.first else { throw WebSyncError.noKey }
        let key = WebSignIn.key(secret: try await chaavi.reveal("password", of: item.id))
        syncKey = key
        return key
    }

    /// The saved sign-ins of `space`, nil when there are none or they cannot be read (`syncStatus` says why).
    func signIn(for space: String) async -> WebSignIn? {
        do {
            let key = try await signInKey()
            guard let blob = try await nas.syncBlob(of: space) else { syncStatus = nil; return nil }
            let found = try WebSignIn.open(blob.data, with: key, workspace: space)
            syncStatus = nil
            return found
        } catch is CancellationError {
            return nil
        } catch {
            syncStatus = error.localizedDescription
            return nil
        }
    }

    /// Saves what this device holds of `space`'s sign-ins over what Nas holds, reading again once when another device wrote first.
    func save(_ local: WebSignIn, for space: String) async {
        guard !local.isEmpty else { return }
        do {
            let key = try await signInKey()
            for _ in 0..<2 {
                let remote = try await nas.syncBlob(of: space)
                let base = try remote.map { try WebSignIn.open($0.data, with: key, workspace: space) }
                let sealed = try (base?.merged(with: local) ?? local).sealed(with: key, workspace: space)
                if try await nas.putSyncBlob(sealed, to: space, replacing: remote?.version) != nil { syncStatus = nil; return }
            }
            syncStatus = "Sign-ins changed on another device while saving."
        } catch is CancellationError {
            return
        } catch {
            syncStatus = error.localizedDescription
        }
    }
}

/// Why the sign-in key cannot be read.
enum WebSyncError: LocalizedError {
    /// Chaavi holds no login named `dadi-browser-sync` yet.
    case noKey

    var errorDescription: String? { "Set up sign-in sync in Thaali first." }
}
