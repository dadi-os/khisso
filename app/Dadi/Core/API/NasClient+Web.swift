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

    /// POST /web/workspaces/:id/tabs: a new pointer at `url`, nothing opened on the box.
    func createLocalTab(in workspace: String, url: String) async throws -> WebTab {
        try await client.post("/web/workspaces/\(workspace)/tabs", body: WebTabCreate(where_: "local", url: url))
    }

    /// PATCH /web/tabs/:id: pins or favorites a tab (or takes either off).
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
}
