import Foundation

/// One workspace's sealed sign-in blob as Nas stores it: opaque bytes and the version that guards writes.
struct WebSyncBlob: Sendable, Equatable {
    let data: Data
    /// The ETag's integer, which only grows.
    let version: Int
}

extension NasClient {
    /// GET /web/workspaces/:id/sync: the sealed blob, nil when none was written yet.
    func syncBlob(of workspace: String) async throws -> WebSyncBlob? {
        let answer = try await client.exchange("GET", "/web/workspaces/\(workspace)/sync")
        if answer.status == 404 { return nil }
        guard answer.status == 200, let version = Self.version(answer.headers["etag"]) else { throw ServiceClient.error(status: answer.status, body: answer.body) }
        return WebSyncBlob(data: answer.body, version: version)
    }

    /// PUT /web/workspaces/:id/sync: replaces the blob when `version` is the one held (nil writes the first). Returns the new
    /// version, or nil when another device wrote first (412), so the caller reads, merges and writes again.
    func putSyncBlob(_ data: Data, to workspace: String, replacing version: Int?) async throws -> Int? {
        let guardHeader = version.map { ["If-Match": String($0)] } ?? ["If-None-Match": "*"]
        let headers = guardHeader.merging(["Content-Type": "application/octet-stream", "X-Dadi-Device": "khisso"]) { first, _ in first }
        let answer = try await client.exchange("PUT", "/web/workspaces/\(workspace)/sync", body: data, headers: headers)
        if answer.status == 412 { return nil }
        guard answer.status == 200 else { throw ServiceClient.error(status: answer.status, body: answer.body) }
        return Self.version(answer.headers["etag"]) ?? 0
    }

    /// The integer in a quoted `ETag`.
    static func version(_ etag: String?) -> Int? {
        etag.flatMap { Int($0.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))) }
    }
}
