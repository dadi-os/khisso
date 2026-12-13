import Foundation

/// Chaavi, dadi's passwords: the vault's items, one-at-a-time reveals, the logins and passkeys AutoFill fills, new
/// logins and notes, stars, deletes and generated passwords.
struct ChaaviClient: Sendable {
    /// Chaavi's adapter on dadi, cleartext on the mesh.
    static let baseURL = URL(string: "http://chaavi.dadi")!

    let client: ServiceClient

    /// `actor` names this caller to Chaavi (`X-Dadi-Actor`) so a use of a secret is recorded as made by it: the app is
    /// `khisso`, the AutoFill extension `khisso-autofill`, the identity sync `khisso-sync`.
    init(session: URLSession, actor: String = "khisso") {
        self.init(transport: Transport(session: session), actor: actor)
    }

    init(transport: Transport, actor: String = "khisso") {
        client = ServiceClient(transport: transport, baseURL: Self.baseURL, headers: ["X-Dadi-Actor": actor])
    }

    /// The same client, acting as `actor`.
    func acting(as actor: String) -> ChaaviClient {
        ChaaviClient(client: ServiceClient(transport: client.transport, baseURL: client.baseURL, headers: ["X-Dadi-Actor": actor]))
    }

    private init(client: ServiceClient) {
        self.client = client
    }

    /// What GET /v1/events announces: the vault's items or folders changed, or one item's secret was used (which changes
    /// neither, so it needs no AutoFill resync).
    enum Event: Sendable, Equatable {
        case changed
        case used(id: String)
    }

    /// GET /v1/events: one element per event. An event that is not a recognised use reads as a change, which makes the
    /// store read the vault again.
    func events() async throws -> AsyncThrowingStream<Event, Error> {
        let lines = try await client.lines("/v1/events", idle: 45)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in lines where line.hasPrefix("data:") {
                        continuation.yield(Self.event(from: line))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The event one `data:` line carries.
    static func event(from line: String) -> Event {
        struct Wire: Decodable { let type: String; let id: String? }
        if let wire = try? JSONDecoder().decode(Wire.self, from: Data(line.dropFirst("data:".count).utf8)), wire.type == "used", let id = wire.id {
            return .used(id: id)
        }
        return .changed
    }

    /// GET /v1/items.
    func items() async throws -> [ChaaviItem] {
        struct Response: Decodable { let items: [ChaaviItem] }
        let response: Response = try await client.get("/v1/items")
        return response.items
    }

    /// GET /v1/folders.
    func folders() async throws -> [ChaaviFolder] {
        struct Response: Decodable { let folders: [ChaaviFolder] }
        let response: Response = try await client.get("/v1/folders")
        return response.folders
    }

    /// POST /v1/items: saves a new login or note and returns it.
    func create(_ item: ChaaviNewItem) async throws -> ChaaviItem {
        try await client.post("/v1/items", body: item, encoder: ServiceJSON.verbatimEncoder)
    }

    /// PATCH /v1/items/:id: stars or unstars an item.
    func setFavorite(_ favorite: Bool, of itemId: String) async throws -> ChaaviItem {
        try await client.patch("/v1/items/\(itemId)", body: ChaaviFavorite(favorite: favorite), encoder: ServiceJSON.verbatimEncoder)
    }

    /// DELETE /v1/items/:id.
    func delete(_ itemId: String) async throws {
        try await client.delete("/v1/items/\(itemId)")
    }

    /// POST /v1/generate: a new password, not stored anywhere.
    func generate(length: Int, symbols: Bool) async throws -> String {
        struct Response: Decodable { let password: String }
        let response: Response = try await client.post("/v1/generate", body: ChaaviGenerate(length: length, special: symbols), encoder: ServiceJSON.verbatimEncoder)
        return response.password
    }

    /// POST /v1/items/:id/reveal: one secret value.
    func reveal(_ field: String, of itemId: String) async throws -> String {
        struct Response: Decodable { let value: String }
        let response: Response = try await client.post("/v1/items/\(itemId)/reveal", body: ChaaviReveal(field: field))
        return response.value
    }

    /// POST /v1/items/:id/login: the login's username and password together.
    func login(of itemId: String) async throws -> ChaaviLogin {
        try await client.post("/v1/items/\(itemId)/login", body: EmptyBody())
    }

    /// POST /v1/items/:id/passkey: the login's first passkey, key included.
    func passkey(of itemId: String) async throws -> ChaaviPasskey {
        try await client.post("/v1/items/\(itemId)/passkey", body: EmptyBody())
    }

    /// POST /v1/items/:id/totp: the current one-time code.
    func totp(of itemId: String) async throws -> ChaaviTotp {
        try await client.post("/v1/items/\(itemId)/totp", body: EmptyBody())
    }
}
