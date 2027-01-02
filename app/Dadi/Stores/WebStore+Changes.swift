import Foundation

/// The phone's own changes to the browser: each shows at once and reaches Nas through the outbox, in order, so the screen never
/// waits on the box and a change survives the box being out of reach or the app ending. Renaming and deleting a workspace are the
/// exceptions: they wait for the box, since deleting erases a profile and the box says why when it refuses.
@MainActor
extension WebStore {
    /// Sends one change of the outbox; what the box answers is written into the tree it last said, so the screen does not flicker
    /// back before the next read.
    func deliver(_ change: WebChange) async throws {
        switch change {
        case .create(let id, let workspace, let url, let title, let after, let pinned, let folder):
            let made = try await nas.createLocalTab(in: workspace, id: id, url: url, title: title, after: after, pinned: pinned, folder: folder)
            serve(servedTree?.with(tab: made))
        case .newWorkspace(let id, let name):
            let made = try await nas.createWorkspace(name: name)
            serve(servedTree?.with(workspace: made, replacing: id))
        case .delete(let id):
            try await nas.removeTab(id)
            serve(servedTree?.applying([change]))
        case .patch(let id, let patch):
            let answered = try await nas.setTab(id, patch)
            serve(servedTree?.applying([change]).with(tab: answered))
        case .local(let id, let report):
            _ = try await nas.reportLocal(id, report)
            serve(servedTree?.applying([change]))
        case .opened(let id):
            _ = try await nas.opened(id)
            serve(servedTree?.applying([change]))
        }
    }

    /// Says `message` at the popover's foot for a few seconds, with `action` when there is one.
    func say(_ message: String, action: WebNotice.Action? = nil) {
        let said = WebNotice(message: message, action: action)
        notice = said
        forgetNotice?.cancel()
        forgetNotice = Task {
            try? await Task.sleep(for: Self.noticeWindow)
            if !Task.isCancelled, notice == said { notice = nil }
        }
    }

    /// Does what the foot's button says.
    func act(_ action: WebNotice.Action) {
        notice = nil
        forgetNotice?.cancel()
        switch action {
        case .retry: outbox.retry()
        }
    }

    // MARK: Tabs

    /// Records what `tab`'s page shows, once the page has been still for a second, so a quick run of redirects is one write.
    func report(_ tab: WebTab, _ state: WebPageState) {
        reporting[tab.id]?.cancel()
        reporting[tab.id] = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            outbox.enqueue(.local(id: tab.id, WebLocalReport(url: state.url?.absoluteString, title: state.title.isEmpty ? nil : state.title, canBack: state.canGoBack, canForward: state.canGoForward, loading: false)))
        }
    }

    /// Makes a pointer at `address` in `space`, shown the moment it is asked for under an id the phone mints; `after` places it
    /// after that tab (`""` first). Nil when `space` has no place on the box yet (a workspace just named).
    func createTab(in space: WebWorkspace, address: URL, after: String? = nil) -> WebTab? {
        guard !space.isPending else { return nil }
        let id = WebTab.mintId()
        outbox.enqueue(.create(id: id, workspace: space.id, url: address.absoluteString, title: nil, after: after, pinned: false))
        return tree?.tabs.first { $0.id == id }
    }

    /// Pins or unpins `tab`; a pinned page that is loaded is pinned at the address it is on. A shake takes it back. A file
    /// or terminal tab is the box's, so its pin waits for the box (``pin(_:_:)``).
    func setPinned(_ tab: WebTab, _ pinned: Bool) {
        guard tab.isWeb else {
            Task { await pin(tab, pinned) }
            return
        }
        let before = current(tab)
        let live = pinned ? pages[tab.id]?.state.url?.absoluteString : nil
        let patch = WebTabPatch(pinned: pinned, pinnedUrl: live.flatMap { Self.pinnable($0) ? $0 : nil })
        outbox.enqueue(.patch(id: tab.id, patch))
        undo?.record(key: "web-pin-\(tab.id)", name: pinned ? "Pin Tab" : "Unpin Tab") { [weak self] in
            self?.outbox.enqueue(.patch(id: tab.id, WebTabPatch(pinned: before.pinned, pinnedUrl: before.pinned ? before.pinAddress : nil)))
        } redo: { [weak self] in
            self?.outbox.enqueue(.patch(id: tab.id, patch))
        }
    }

    /// Whether `address` can be a pin: a page, not a blank one.
    private static func pinnable(_ address: String) -> Bool { !WebTab.isBlankAddress(address) && address.hasPrefix("http") }

    /// Where `tab`'s page is now: the live page's address when it is loaded here, else the address the box holds.
    func address(of tab: WebTab) -> String? { pages[tab.id]?.state.url?.absoluteString ?? current(tab).url }

    /// Whether a pinned tab is somewhere other than its pin: it can be returned to it, or the pin can be updated to where it is.
    func isAway(_ tab: WebTab) -> Bool { current(tab).isAway(at: address(of: tab)) }

    /// Takes a pinned tab back to its pin: a loaded page goes there, an unloaded pointer is set back to it. A shake takes it
    /// back to where it was.
    func returnToPin(_ tab: WebTab) {
        let now = current(tab)
        guard let pin = now.pinAddress, isAway(now), let left = address(of: now) else { return }
        go(tab.id, to: pin)
        undo?.record(key: "web-return-\(tab.id)", name: "Return to Pin") { [weak self] in
            self?.go(tab.id, to: left)
        } redo: { [weak self] in
            self?.go(tab.id, to: pin)
        }
    }

    /// Sends tab `id` to `address`: its page there when it is loaded, else its pointer.
    private func go(_ id: String, to address: String) {
        if let page = pages[id], let url = URL(string: address) {
            page.load(url)
        } else {
            outbox.enqueue(.local(id: id, WebLocalReport(url: address)))
        }
    }

    /// Makes the page a pinned tab is on its pin, and says so. A shake takes it back.
    func updatePin(_ tab: WebTab) {
        let now = current(tab)
        guard isAway(now), let address = address(of: now), Self.pinnable(address) else { return }
        let was = now.pinAddress
        outbox.enqueue(.patch(id: tab.id, WebTabPatch(pinnedUrl: address)))
        say("Pinned tab updated to \(Self.words(address))")
        undo?.record(key: "web-pinned-address-\(tab.id)", name: "Update Pinned Tab") { [weak self] in
            guard let was else { return }
            self?.outbox.enqueue(.patch(id: tab.id, WebTabPatch(pinnedUrl: was)))
        } redo: { [weak self] in
            self?.outbox.enqueue(.patch(id: tab.id, WebTabPatch(pinnedUrl: address)))
        }
    }

    /// An address as a short phrase: the host and path, no scheme, no `www.` and no trailing slash.
    nonisolated static func words(_ address: String) -> String {
        guard let url = URL(string: address), let host = url.host() else { return address }
        let path = url.path == "/" ? "" : url.path.hasSuffix("/") ? String(url.path.dropLast()) : url.path
        return (host.hasPrefix("www.") ? String(host.dropFirst(4)) : host) + path
    }

    /// Unloads a loaded page on this phone: the tab stays, as a pointer where it was left. Nothing is sent: a pinned tab is not
    /// set back to its pin and the shared address and history are left as they are; Return to pin is the only way back. A shake
    /// lights the page again. A terminal is the box's, so its unload waits for the box (``unloadTerminal(_:)``).
    func unload(_ tab: WebTab) {
        guard !tab.isTerminal else {
            Task { await unloadTerminal(tab) }
            return
        }
        let now = current(tab)
        let loaded = pages[tab.id] != nil
        drop(tab.id)
        guard loaded else { return }
        undo?.record(key: "web-unload-\(tab.id)", name: "Unload Tab") { [weak self] in
            guard let self else { return }
            Task { _ = await self.light(self.current(now)) }
        } redo: { [weak self] in
            self?.drop(tab.id)
        }
    }

    /// Lets go of the live web view of tab `id`, so the page is unloaded and its memory is released.
    func drop(_ id: String) {
        pages[id]?.unload()
        pages[id] = nil
    }

    /// Deletes a pointer: it leaves at once and the delete reaches Nas through the outbox. A shake brings it back. A tab
    /// the box owns waits for the box (``deleteBoxTab(_:)``).
    func delete(_ tab: WebTab) {
        guard tab.isWeb else {
            Task { await deleteBoxTab(tab) }
            return
        }
        guard let gone = remove(tab) else { return }
        /// The id the tab has now, which changes when an undo has to make it again.
        var held = gone.tabId
        undo?.record(key: "web-delete-\(tab.id)", name: "Delete Tab") { [weak self] in
            held = self?.restore(gone) ?? held
        } redo: { [weak self] in
            guard let self, let made = tree?.tabs.first(where: { $0.id == held }) else { return }
            _ = remove(made)
        }
    }

    /// Takes `tab` out for good: its page is let go and the delete goes through the outbox.
    func discard(_ tab: WebTab) {
        drop(tab.id)
        reporting[tab.id]?.cancel()
        reporting[tab.id] = nil
        outbox.enqueue(.delete(id: tab.id))
    }

    /// Takes `tab` out, answering what it takes to make it again; nil before the tree is read.
    private func remove(_ tab: WebTab) -> WebDeletion? {
        guard let tree else { return nil }
        let siblings = tree.tabs.filter { !$0.isPane && $0.workspaceId == tab.workspaceId && $0.folderId == tab.folderId && $0.pinned == tab.pinned }.sorted { $0.order < $1.order }
        let at = siblings.firstIndex { $0.id == tab.id } ?? 0
        let gone = WebDeletion(tabId: tab.id, workspaceId: tab.workspaceId, url: tab.url ?? "about:blank", title: tab.title ?? "", pinned: tab.pinned, folder: tab.folderId, after: at > 0 ? siblings[at - 1].id : "")
        discard(tab)
        return gone
    }

    /// Brings a deleted tab back and answers its id: a delete still waiting is taken back, else the tab is made again where it
    /// was (pinned again when it was, and in the folder it was in while that folder is still there).
    private func restore(_ gone: WebDeletion) -> String {
        if outbox.cancelDelete(gone.tabId) { return gone.tabId }
        let after = gone.after.flatMap { prior in prior.isEmpty || tree?.tabs.contains(where: { $0.id == prior }) == true ? prior : nil }
        let id = WebTab.mintId()
        let folder = gone.folder.flatMap { held in tree?.folders.contains { $0.id == held } == true ? held : nil }
        outbox.enqueue(.create(id: id, workspace: gone.workspaceId, url: gone.url, title: gone.title, after: gone.folder == folder ? after : nil, pinned: gone.pinned, folder: folder))
        return id
    }

    /// Opens a link a page asked for in a new tab of the same workspace, right after `tab` (first among the unpinned when `tab` is
    /// pinned), lights it and brings it to the front by naming it in `foreground`.
    func openLinked(_ url: URL, from tab: WebTab) async {
        let now = current(tab)
        guard let space = tree?.workspaces.first(where: { $0.id == now.workspaceId }), let made = createTab(in: space, address: url, after: now.pinned ? "" : now.id) else { return }
        _ = await light(made)
        foreground = made.id
    }

    /// Takes the tab a link opened, once the popover has switched to it.
    func takeForeground() { foreground = nil }

    /// Lights `tab`: makes its page in the workspace's own data store (cookies and local data stay on this phone between runs),
    /// loads it, and tells Nas it was opened. Every tab, a pinned one too, opens where it was left, on this phone or the last
    /// device to report it; only Return to pin goes to the pinned address. A page already lit is returned as it is, so a tab is one page for the run.
    func light(_ tab: WebTab) async -> WebPageController {
        if let held = pages[tab.id] { return held }
        let page = WebPageController(space: tab.workspaceId, start: tab.url.flatMap(URL.init(string:)) ?? URL(string: "about:blank")!)
        page.onChange = { [weak self] state in self?.report(tab, state) }
        page.onTerminate = { [weak self] in self?.drop(tab.id) }
        page.onNewWindow = { [weak self] url in Task { await self?.openLinked(url, from: tab) } }
        pages[tab.id] = page
        page.start()
        outbox.enqueue(.opened(id: tab.id))
        return page
    }

    // MARK: Workspaces

    /// Makes a workspace named `name`: its row shows at once and the box makes it through the outbox. False for a blank name.
    @discardableResult
    func createWorkspace(named name: String) -> Bool {
        let named = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !named.isEmpty, let tree else { return false }
        outbox.enqueue(.newWorkspace(id: WebWorkspace.pending(name: named, order: tree.spaces.count).id, name: named))
        return true
    }

    /// Whether the box could not make this temporary workspace and the outbox gave up on it.
    func failed(_ workspace: WebWorkspace) -> Bool {
        _ = queueChanges
        return outbox.failedWorkspaces.contains(workspace.id)
    }

    /// Drops a workspace create that gave up.
    func discard(_ workspace: WebWorkspace) { outbox.discard(workspace: workspace.id) }

    /// Renames a workspace; the box answers first, since it can refuse. False (with `writeProblem`) when it did. A shake
    /// takes it back.
    func rename(_ workspace: WebWorkspace, to name: String) async -> Bool {
        let named = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !named.isEmpty, named != workspace.name else { return true }
        let before = workspace.name
        guard await write(workspace.id, name: named) else { return false }
        undo?.record(key: "web-workspace-\(workspace.id)", name: "Rename Workspace") { [weak self] in
            Task { _ = await self?.write(workspace.id, name: before) }
        } redo: { [weak self] in
            Task { _ = await self?.write(workspace.id, name: named) }
        }
        return true
    }

    /// Writes a workspace's name to the box, saying why when it refuses.
    private func write(_ id: String, name: String) async -> Bool {
        do {
            try await LocalNotice.watching("web.workspace.\(id)", "Couldn’t rename the workspace") { try await nas.renameWorkspace(id, to: name) }
            await load()
            return true
        } catch {
            writeProblem = "Couldn't rename the workspace: \(error.localizedDescription)"
            return false
        }
    }

    /// Deletes a workspace with its tabs, and what it kept on this phone; the box answers first, since it can refuse.
    func delete(_ workspace: WebWorkspace) async {
        do {
            try await LocalNotice.watching("web.workspace.\(workspace.id)", "Couldn’t delete the workspace") { try await nas.removeWorkspace(workspace.id) }
            await load()
        } catch {
            writeProblem = "Couldn't delete the workspace: \(error.localizedDescription)"
        }
    }

    /// Lets go of everything this phone kept for a workspace that has left the tree: its pages, then its data store.
    func forget(workspace id: String) async {
        for (tab, page) in pages where page.space == id { drop(tab) }
        await WebProfile.erase(workspace: id)
    }
}
