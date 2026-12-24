import Foundation

/// Nas's browser: the workspace and tab tree, the pointers this device opens and what it reports about them.
extension NasClient {
    /// GET /web/tree: the browser's workspaces and tabs.
    func webTree() async throws -> WebTree {
        try await client.get("/web/tree")
    }

    /// POST /web/tabs/:id/opened: this device lit the pointer, which restarts its 36 hours.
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
    func createLocalTab(in workspace: String, id: String? = nil, url: String, title: String? = nil, after: String? = nil, pinned: Bool = false) async throws -> WebTab {
        try await client.post("/web/workspaces/\(workspace)/tabs", body: WebTabCreate(id: id, where_: "local", url: url, pinned: pinned ? true : nil, title: title, after: after))
    }

    /// POST /web/workspaces: a new workspace of Ankur's.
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

    /// PATCH /web/tabs/:id: pins a tab or takes the pin off, or changes a pinned tab's bookmark.
    func setTab(_ tab: String, _ patch: WebTabPatch) async throws {
        let _: WebTabPatched = try await client.patch("/web/tabs/\(tab)", body: patch)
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

    /// POST /tasks/browser/:id/interrupt: the helper stops after the action it is in; its agent hears "interrupted by Ankur".
    func interrupt(route: String) async throws -> NasTask {
        try await client.post("/tasks/\(route)/interrupt", body: WebNoBody())
    }

    /// POST /web/tabs/:id/input: pointer and keyboard events into a tab on the box; any of them counts as use of the tab.
    func sendInput(_ events: [WebInputEvent], to tab: String) async throws {
        let _: WebInputAck = try await client.post("/web/tabs/\(tab)/input", body: WebInputRequest(events: events))
    }
}
