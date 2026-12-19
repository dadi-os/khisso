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
    func createLocalTab(in workspace: String, url: String, title: String? = nil, after: String? = nil) async throws -> WebTab {
        try await client.post("/web/workspaces/\(workspace)/tabs", body: WebTabCreate(where_: "local", url: url, title: title, after: after))
    }

    /// PATCH /web/tabs/:id: pins a tab or takes the pin off.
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
