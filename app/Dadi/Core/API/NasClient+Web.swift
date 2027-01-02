import Foundation

/// Nas's browser: the workspace and tab tree, the pointers this device opens and what it reports about them.
extension NasClient {
    /// GET /web/tree?v=4: the workspaces, their folders and their tabs of every kind.
    func webTree() async throws -> WebTree {
        try await client.get("/web/tree", query: [URLQueryItem(name: "v", value: "4")])
    }

    /// POST /web/workspaces/:id/tabs: a file tab, a terminal or a tab that shows nothing yet.
    func createBoxTab(in workspace: String, _ body: WebBoxTabCreate) async throws -> WebTab {
        try await client.post("/web/workspaces/\(workspace)/tabs", body: body)
    }

    /// POST /web/tabs/:id/become: turns a tab into a page, a file tab or a terminal in place, keeping its id and position. A
    /// tab already of that kind is answered as it is.
    func become(_ tab: String, _ body: WebBecome) async throws -> WebTab {
        try await client.post("/web/tabs/\(tab)/become", body: body)
    }

    /// POST /web/workspaces/:id/folders: a new folder, last among the pinned.
    func createFolder(in workspace: String, name: String) async throws -> WebFolder {
        try await client.post("/web/workspaces/\(workspace)/folders", body: WebFolderName(name: name))
    }

    /// PATCH /web/folders/:id: renames it.
    func renameFolder(_ id: String, to name: String) async throws {
        let _: WebFolder = try await client.patch("/web/folders/\(id)", body: WebFolderName(name: name))
    }

    /// DELETE /web/folders/:id: removes an empty folder; 409 `folder_not_empty` while it holds tabs.
    /// PATCH /web/folders/:id: moves the folder to after `after` in the pinned tier (`""` is first).
    func placeFolder(_ id: String, after: String) async throws {
        let _: WebFolder = try await client.patch("/web/folders/\(id)", body: WebFolderPlace(after: after))
    }

    /// DELETE /web/folders/:id: removes an empty folder; 409 `folder_not_empty` while it holds tabs.
    func removeFolder(_ id: String) async throws {
        try await client.delete("/web/folders/\(id)")
    }

    /// POST /web/tabs/:id/freeze on a terminal tab: unloads it. Its shell ends with everything running in it and the tab
    /// stays, `gone`, at the folder the shell was in with its command history.
    @discardableResult
    func unloadTerminal(_ tab: String) async throws -> WebTab {
        try await client.post("/web/tabs/\(tab)/freeze", body: WebNoBody())
    }

    /// POST /web/tabs/:id/freeze on a composed tab: unloads every pane as its kind does (a terminal's shell ends) and
    /// answers the composed tab. The arrangement, every address and every pin stay.
    @discardableResult
    func unloadComposed(_ tab: String) async throws -> WebTab {
        try await client.post("/web/tabs/\(tab)/freeze", body: WebNoBody())
    }

    /// POST /web/tabs/:id/opened: this device lit the pointer, which restarts its 36 hours. Opening a terminal tab whose
    /// shell has ended starts a shell in the folder it was left in, with its history.
    func opened(_ tab: String) async throws -> WebTab {
        try await client.post("/web/tabs/\(tab)/opened", body: WebNoBody())
    }

    /// PATCH /web/tabs/:id/local: what the page on this device shows now.
    func reportLocal(_ tab: String, _ report: WebLocalReport) async throws -> WebTab {
        try await client.patch("/web/tabs/\(tab)/local", body: report)
    }

    /// POST /web/workspaces/:id/tabs: a new pointer at `url`, nothing opened on the box; `after` places it after that tab (`""` first).
    /// Under a client-made `id` the same call again is the same tab (200), and an id of another workspace's tab is 409
    /// `tab_id_conflict`.
    func createLocalTab(in workspace: String, id: String? = nil, url: String, title: String? = nil, after: String? = nil, pinned: Bool = false, folder: String? = nil) async throws -> WebTab {
        try await client.post("/web/workspaces/\(workspace)/tabs", body: WebTabCreate(id: id, where_: "local", url: url, pinned: pinned ? true : nil, folderId: folder, title: title, after: after))
    }

    /// POST /web/workspaces: a new workspace of the owner's.
    func createWorkspace(name: String) async throws -> WebWorkspace {
        let made: WebWorkspaceMade = try await client.post("/web/workspaces", body: WebWorkspaceName(name: name))
        return made.workspace
    }

    /// PATCH /web/workspaces/:id: renames it.
    func renameWorkspace(_ id: String, to name: String) async throws {
        let _: WebWorkspace = try await client.patch("/web/workspaces/\(id)", body: WebWorkspaceName(name: name))
    }

    /// DELETE /web/workspaces/:id: removes it with its tabs.
    func removeWorkspace(_ id: String) async throws {
        try await client.delete("/web/workspaces/\(id)")
    }

    /// PATCH /web/tabs/:id: pins a tab or takes the pin off, changes a pinned tab's bookmark, moves it to a folder or a
    /// workspace, says where a file tab is, or returns a pinned tab to its pin. Answers the tab as it stands.
    @discardableResult
    func setTab(_ tab: String, _ patch: WebTabPatch) async throws -> WebTab {
        let patched: WebTabPatched = try await client.patch("/web/tabs/\(tab)", body: patch)
        return patched.tab
    }

    /// DELETE /web/tabs/:id: removes the pointer.
    func removeTab(_ tab: String) async throws {
        try await client.delete("/web/tabs/\(tab)")
    }

    /// GET /web/tabs/:id/favicon: the icon Nas holds for a tab, at the path its `favicon_url` names (versioned, so it never changes under one path).
    func favicon(path: String) async throws -> Data {
        let parts = path.split(separator: "?", maxSplits: 1).map(String.init)
        let query = parts.count == 2 ? (URLComponents(string: "?" + parts[1])?.queryItems ?? []) : []
        return try await client.data(parts[0], query: query)
    }

    /// The stream may go this many seconds without a byte: the first frame waits on the encoder starting, and a still page sends
    /// little after.
    static let streamIdle: TimeInterval = 15

    /// GET /web/tabs/:id/stream: the tab's page as raw H.264 (Annex B), for as long as it is read.
    func tabStream(_ tab: String, profile: StreamProfile) async throws -> URLSession.AsyncBytes {
        try await client.bytes("/web/tabs/\(tab)/stream", query: [
            URLQueryItem(name: "fps", value: String(profile.fps)),
            URLQueryItem(name: "width", value: String(profile.width)),
            URLQueryItem(name: "kbps", value: String(profile.kbps)),
        ], idle: Self.streamIdle)
    }

    /// POST /tasks/browser/:id/interrupt: the helper stops after the action it is in; its agent hears "interrupted by the owner".
    func interrupt(route: String) async throws -> NasTask {
        try await client.post("/tasks/\(route)/interrupt", body: WebNoBody())
    }

    /// POST /web/tabs/:id/input: pointer and keyboard events into a tab on the box; any of them counts as use of the tab.
    func sendInput(_ events: [WebInputEvent], to tab: String) async throws {
        let _: WebInputAck = try await client.post("/web/tabs/\(tab)/input", body: WebInputRequest(events: events))
    }
}
