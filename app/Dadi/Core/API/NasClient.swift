import Foundation

/// Nas, the box itself: health, the devices on dadi, its logs, and the files in the dadi home.
struct NasClient: Sendable {
    /// Nas's address on dadi, served by Caddy on the box.
    static let baseURL = URL(string: "http://nas.dadi")!

    let client: ServiceClient
    /// The same service for `/fs` calls, which say they come from the owner (`X-Dadi-By: user`), so Nas reads and writes as
    /// his account and his private folders open, as thaali's file calls do.
    let files: ServiceClient

    init(session: URLSession) {
        self.init(transport: Transport(session: session))
    }

    init(transport: Transport) {
        client = ServiceClient(transport: transport, baseURL: Self.baseURL)
        files = ServiceClient(transport: transport, baseURL: Self.baseURL, headers: ["X-Dadi-By": "user"])
    }

    /// A file's bytes can take a while over the mesh.
    static let fileTimeout: TimeInterval = 120

    /// GET /events?v=4: one element per change to the helper tasks, terminals and workspaces, a file or terminal tab's own
    /// state included, which the box sends only to a reader of schema 4.
    func changes() async throws -> AsyncThrowingStream<Void, Error> {
        try await client.changes("/events", query: [URLQueryItem(name: "v", value: "4")])
    }

    /// GET /status.
    func status() async throws -> NasStatus {
        try await client.get("/status")
    }

    /// GET /clients: every device on dadi, and setup codes not yet used.
    func devices() async throws -> [NasClientDevice] {
        struct Response: Decodable { let clients: [NasClientDevice] }
        let response: Response = try await client.get("/clients")
        return response.clients
    }

    /// GET /logs at `level`, newest first.
    func logs(level: String, limit: Int) async throws -> [NasLogEntry] {
        struct Response: Decodable { let entries: [NasLogEntry] }
        let response: Response = try await client.get("/logs", query: [URLQueryItem(name: "level", value: level), URLQueryItem(name: "limit", value: String(limit))])
        return response.entries
    }

    /// GET /tasks: every browser and terminal helper task.
    func tasks() async throws -> [NasTask] {
        try await client.get("/tasks")
    }

    /// POST /tasks/:kind/:id/pause: holds an awake task, so its helper stops at the next step; pausing a paused task changes nothing.
    func pause(_ task: NasTask) async throws -> NasTask {
        struct Body: Encodable {}
        return try await client.post("/tasks/\(task.route)/pause", body: Body())
    }

    /// POST /tasks/:kind/:id/resume: hands a paused task back to its helper, with `note` when there is one.
    func resume(_ task: NasTask, note: String?) async throws -> NasTask {
        struct Body: Encodable { let note: String? }
        return try await client.post("/tasks/\(task.route)/resume", body: Body(note: note))
    }

    /// POST /tasks/:kind/:id/stop: ends a paused task and tells its agent.
    func stop(_ task: NasTask) async throws -> NasTask {
        struct Body: Encodable {}
        return try await client.post("/tasks/\(task.route)/stop", body: Body())
    }

    /// GET /fs/stat: one entry. A path that is gone is a `not_found` error (404), which is how a removed file is told.
    func stat(_ path: String) async throws -> NasFileEntry {
        try await files.get("/fs/stat", query: [URLQueryItem(name: "path", value: path)])
    }

    /// GET /fs/list: a folder's entries, folders first and then by name, without dotfiles.
    func list(_ path: String) async throws -> NasFileList {
        try await files.get("/fs/list", query: [URLQueryItem(name: "path", value: path)])
    }

    /// POST /fs/find: the paths under the owner's home whose names match `query`, best first, those under `near` ahead of the
    /// rest.
    func find(_ query: String, near: String) async throws -> NasFound {
        struct Body: Encodable { let query: String; let near: String; let limit: Int }
        return try await files.post("/fs/find", body: Body(query: query, near: near, limit: 50))
    }

    /// GET /fs/raw: the file's bytes, saved under its own name in a temporary folder for the caller to use and remove.
    /// `delegate` hears the transfer's task, for progress.
    func download(_ entry: NasFileEntry, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> URL {
        try await download(path: entry.path, named: entry.name, delegate: delegate)
    }

    /// GET /fs/raw for the file at `path`, saved as `name` like `download(_:)`.
    func download(path: String, named name: String, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> URL {
        try await files.download("/fs/raw", query: [URLQueryItem(name: "path", value: path)], filename: name, timeout: Self.fileTimeout, delegate: delegate)
    }

    /// POST /fs/mkdir: the folder at `path`; one that exists is fine, a file in the way is a `conflict`.
    func makeFolder(_ path: String) async throws {
        struct Body: Encodable { let path: String }
        let _: NasPath = try await files.post("/fs/mkdir", body: Body(path: path))
    }

    /// POST /fs/move: renames or moves `from` to `to`, whose folder must exist. A taken `to` is a `conflict`; nothing is
    /// overwritten.
    func move(_ from: String, to: String) async throws {
        struct Body: Encodable { let from: String; let to: String }
        let _: NasPath = try await files.post("/fs/move", body: Body(from: from, to: to))
    }

    /// POST /fs/trash: moves `path` into the box's trash and answers where it now lies; nothing is deleted, and moving it
    /// back from there restores it.
    @discardableResult
    func trash(_ path: String) async throws -> String {
        struct Body: Encodable { let path: String }
        let moved: NasPath = try await files.post("/fs/trash", body: Body(path: path))
        return moved.path
    }

    /// POST /fs/write: replaces the file at `path` with `data`, which travels inside the request, so it is for small files.
    /// With `ifMatch`, the etag last seen, the box refuses (409 `file_conflict`) when the file is no longer that one, and
    /// nothing is written. Answers the file's new etag.
    @discardableResult
    func write(_ data: Data, to path: String, ifMatch: String? = nil) async throws -> String {
        struct Body: Encodable { let path: String; let data: Data; let ifMatch: String? }
        struct Written: Decodable { let etag: String }
        let written: Written = try await files.post("/fs/write", body: Body(path: path, data: data, ifMatch: ifMatch), timeout: Self.fileTimeout)
        return written.etag
    }

    /// POST /fs/write with text, as thaali's editor saves: `ifMatch` as in `write(_:to:ifMatch:)`. Answers the new etag.
    func write(text: String, to path: String, ifMatch: String?) async throws -> String {
        struct Body: Encodable { let path: String; let content: String; let ifMatch: String? }
        struct Written: Decodable { let etag: String }
        let written: Written = try await files.post("/fs/write", body: Body(path: path, content: text, ifMatch: ifMatch), timeout: Self.fileTimeout)
        return written.etag
    }

    /// GET /events, only its `fs_changed` events: each path of the home as it is written, moved, trashed or made.
    func fileChanges() async throws -> AsyncThrowingStream<NasFileChange, Error> {
        let lines = try await client.lines("/events", query: [URLQueryItem(name: "v", value: "4")], idle: 45)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in lines where line.hasPrefix("data:") {
                        struct Kind: Decodable { let type: String }
                        let data = Data(line.dropFirst(5).utf8)
                        guard (try? ServiceJSON.decoder.decode(Kind.self, from: data))?.type == "fs_changed" else { continue }
                        if let change = try? ServiceJSON.decoder.decode(NasFileChange.self, from: data) { continuation.yield(change) }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// POST /fs/upload: puts the file at `file` in `folder` (created when missing) under `name`. A taken name gets
    /// " (2)", so the answer's path is where it landed, and a link is built from that.
    func upload(_ file: URL, named name: String, mediaType: String, to folder: String) async throws -> NasUploaded {
        try await files.upload("/fs/upload", fields: [(name: "path", value: folder)], file: file, filename: name, mediaType: mediaType, timeout: Self.fileTimeout)
    }

    private static func escaped(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    }

    /// GET /terminals/:id/capture: the last `lines` lines of the terminal's pane as plain text.
    func terminalCapture(_ id: String, lines: Int) async throws -> String {
        struct Response: Decodable { let output: String }
        let response: Response = try await client.get("/terminals/\(Self.escaped(id))/capture", query: [URLQueryItem(name: "lines", value: String(lines))])
        return response.output
    }
}

/// How a view wants a browser's stream.
struct StreamProfile: Sendable, Hashable {
    /// Frames per second.
    let fps: Int
    /// Width in pixels.
    let width: Int
    /// Target bitrate in kilobits per second.
    let kbps: Int

    /// Nas's watch-only defaults, cheap enough to leave open on every pin.
    static let watch = StreamProfile(fps: 5, width: 960, kbps: 600)}

extension NasClient: FolderListing {
    /// GET /fs/list as the Files provider's entries; symlinks are left out.
    func entries(of path: String) async throws -> [ProviderEntry] {
        try await list(path).entries.compactMap(ProviderEntry.init)
    }
}
