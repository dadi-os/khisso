import Foundation

/// Hath, dadi's agent runtime: threads, messages, the router and live events.
/// Paths live here; callers pass only domain values.
struct HathClient: Sendable {
    /// Hath's address on dadi, served by Caddy on the box. Fixed by the mesh's
    /// DNS records, not configuration.
    static let baseURL = URL(string: "http://hath.dadi")!

    /// The router waits on every agent it hands work to before answering.
    static let routerTimeout: TimeInterval = 300

    /// A raw log row can run to megabytes.
    static let logTimeout: TimeInterval = 120

    let client: ServiceClient

    init(session: URLSession) {
        self.init(transport: Transport(session: session))
    }

    init(transport: Transport) {
        client = ServiceClient(transport: transport, baseURL: Self.baseURL)
    }

    /// GET /health, given up after `timeout` seconds.
    func health(timeout: TimeInterval) async throws -> HathHealth {
        try await client.get("/health", timeout: timeout)
    }

    /// GET /threads: every human↔agent conversation. The answer is kept on disk (`HathCache`), so the next launch paints it
    /// at once.
    func threads() async throws -> [ThreadSummary] {
        let data = try await client.data("/threads")
        let threads = try Self.threads(from: data)
        HathCache.keep(data, as: HathCache.threads)
        return threads
    }

    /// The threads in an answer of GET /threads.
    static func threads(from data: Data) throws -> [ThreadSummary] {
        struct Response: Decodable { let threads: [ThreadSummary] }
        return try ServiceJSON.decoder.decode(Response.self, from: data).threads
    }

    /// The threads Hath last listed on this phone, nil before the first answer.
    static func cachedThreads() -> [ThreadSummary]? { HathCache.read(HathCache.threads).flatMap { try? threads(from: $0) } }

    /// GET /agents/:id/messages: a thread's messages, oldest first; `limit` keeps only the newest. Read verbatim, as /thread
    /// is, since DurableMessage names its wire keys.
    func messages(agentId: String, limit: Int? = nil) async throws -> [DurableMessage] {
        struct Response: Decodable { let messages: [DurableMessage] }
        let response: Response = try await client.get("/agents/\(agentId)/messages", query: limit.map { [URLQueryItem(name: "limit", value: String($0))] } ?? [], decoder: ServiceJSON.verbatim)
        return response.messages
    }

    /// GET /agents: every agent, active and retired, each with its parent; kept on disk as the threads are.
    func agents() async throws -> [AgentRecord] {
        let data = try await client.data("/agents")
        let agents = try Self.agents(from: data)
        HathCache.keep(data, as: HathCache.agents)
        return agents
    }

    /// The agents in an answer of GET /agents.
    static func agents(from data: Data) throws -> [AgentRecord] {
        struct Response: Decodable { let agents: [AgentRecord] }
        return try ServiceJSON.decoder.decode(Response.self, from: data).agents
    }

    /// The agents Hath last listed on this phone, nil before the first answer.
    static func cachedAgents() -> [AgentRecord]? { HathCache.read(HathCache.agents).flatMap { try? agents(from: $0) } }

    /// GET /agents/:id/thread: a page of the agent's thread (messages and the work blocks between them, each with its entries
    /// on the page), the newest `limit` units when `before` is nil; pass a page's `nextBefore` for the page before it. Tool
    /// inputs keep the agent's own keys, so it is read verbatim.
    func thread(agentId: String, limit: Int, before: String? = nil) async throws -> ThreadPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let before { query.append(URLQueryItem(name: "before", value: before)) }
        return try await client.get("/agents/\(agentId)/thread", query: query, decoder: ServiceJSON.verbatim)
    }

    /// GET /agents/:id/logs/:log_id: one raw log row, for a tool result a work block cut short.
    func log(agentId: String, logId: String) async throws -> LogRecord {
        let response: LogResponse = try await client.get("/agents/\(agentId)/logs/\(logId)", timeout: Self.logTimeout, decoder: ServiceJSON.verbatim)
        return response.log
    }

    /// POST /agents/:id/sessions/:task_id/halt: stops a helper task. `taskId` is its full
    /// `task/<kind>/<id>` address, escaped into one path segment.
    func haltSession(agentId: String, taskId: String) async throws {
        struct Halted: Decodable {}
        struct Body: Encodable {}
        let segment = taskId.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        let _: Halted = try await client.post("/agents/\(agentId)/sessions/\(segment)/halt", body: Body())
    }

    /// GET /agents/:id/reminders: the agent's reminders, next run first, active and ended.
    func reminders(agentId: String) async throws -> Reminders {
        try await client.get("/agents/\(agentId)/reminders")
    }

    /// DELETE /reminders/:id: the owner cancels a reminder.
    func cancelReminder(_ id: String) async throws {
        try await client.delete("/reminders/\(id)")
    }

    /// POST /agents/:id/stop: ends the agent's work in progress and halts the helper tasks it started.
    func stop(agentId: String) async throws -> StopResult {
        struct Body: Encodable {}
        return try await client.post("/agents/\(agentId)/stop", body: Body())
    }

    /// POST /agents/:id/read: the owner has read `agentId`'s thread through `seq`.
    func markRead(_ agentId: String, through seq: Int) async throws -> ThreadRead {
        try await client.post("/agents/\(agentId)/read", body: ThreadReadRequest(seq: seq))
    }

    /// GET /router: whether the router is routing now, for a device that connects while it routes.
    func routing() async throws -> Bool {
        let response: RouterState = try await client.get("/router")
        return response.routing
    }

    /// POST /router: hand words to the router, which sends them on as the owner. Files go as `file://` links in `content`.
    func route(_ content: String) async throws -> PostRouterResponse {
        try await client.post("/router", body: RouterRequest(content: content), timeout: Self.routerTimeout)
    }

    /// POST /messages: send a message to an agent as the owner. Files go as `file://` links in `content`.
    func send(_ content: String, to agentId: String) async throws -> PostMessageResponse {
        try await client.post("/messages", body: MessageRequest(toAgentId: agentId, content: content))
    }

    /// POST /push/devices: registers this phone's APNs token, or refreshes it. `push` in the answer is whether Hath is set up to
    /// send to it.
    func registerPushDevice(_ device: PushDevice) async throws -> PushRegistered {
        try await client.post("/push/devices", body: device)
    }

    /// DELETE /push/devices/:token: forgets this phone's APNs token. Hath answers the same whether or not it knew it.
    func removePushDevice(token: String) async throws {
        try await client.delete("/push/devices/\(token)")
    }

    /// Hath pings its event stream every 20 s, so this long without a byte
    /// means the connection is gone.
    static let eventsIdle: TimeInterval = 45

    /// GET /events: Hath's live events until the stream ends or goes quiet.
    func events() async throws -> AsyncThrowingStream<HathEvent, Error> {
        Self.events(from: try await client.lines("/events", idle: Self.eventsIdle))
    }

    /// Parses Server-Sent Events lines into events. Comments and blank lines are
    /// skipped; a `data:` payload that does not decode ends the stream with its
    /// error.
    static func events<Lines: AsyncSequence & Sendable>(from lines: Lines) -> AsyncThrowingStream<HathEvent, Error> where Lines.Element == String {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        let event = try ServiceJSON.decoder.decode(HathEvent.self, from: Data(payload.utf8))
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
