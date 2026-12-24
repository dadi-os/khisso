import Foundation

/// What the notification service extension reads from Hath to turn an alert's placeholder into the message: the agent's
/// name and the message's preview. It is plain `URLSession` against Hath's address, because the in-app node does not exist in
/// an extension; the phone reaches the box over the device VPN. The app compiles it too, for its tests.
struct NotificationFetch: Sendable {
    /// What the notification shows.
    struct Content: Equatable, Sendable {
        let title: String
        let body: String
    }

    /// Why the placeholder stayed; `code` is stable for the log.
    enum Failure: Error, Equatable {
        case unreachable
        case status(Int)
        case undecodable
        case messageMissing
        case messageEmpty

        /// The stable code the extension logs.
        var code: String {
            switch self {
            case .unreachable: "notify_unreachable"
            case .status: "notify_status"
            case .undecodable: "notify_undecodable"
            case .messageMissing: "notify_message_missing"
            case .messageEmpty: "notify_message_empty"
            }
        }
    }

    /// Hath's address on dadi.
    static let baseURL = URL(string: "http://hath.dadi")!
    /// The longest a request may take: well inside the extension's budget of about 30 s.
    static let timeout: TimeInterval = 8

    let session: URLSession
    var baseURL = Self.baseURL

    /// The message `seq` of `agentId`'s thread as a notification: the agent's name (its id when the name cannot be read)
    /// over the message's preview.
    func content(agentId: String, seq: Int) async throws -> Content {
        async let message = text(of: seq, agentId: agentId)
        async let name = agentName(agentId)
        let body = try await message
        return Content(title: await name ?? agentId, body: body)
    }

    /// A notification that is not a message, as Hath holds it: its own title and words.
    func content(notificationId: String) async throws -> Content {
        struct Answer: Decodable {
            let title: String
            let text: String
        }
        let answer: Answer = try await get("/notifications/\(notificationId)")
        return Content(title: answer.title, body: answer.text)
    }

    private func text(of seq: Int, agentId: String) async throws -> String {
        struct Answer: Decodable {
            struct Message: Decodable {
                let seq: Int
                let content: String
            }

            let messages: [Message]
        }
        let query = [URLQueryItem(name: "since_seq", value: String(max(seq - 1, 0))), URLQueryItem(name: "limit", value: "1")]
        let answer: Answer = try await get("/agents/\(agentId)/messages", query: query)
        guard let message = answer.messages.first(where: { $0.seq == seq }) else { throw Failure.messageMissing }
        let preview = MessagePreview.of(message.content)
        guard !preview.isEmpty else { throw Failure.messageEmpty }
        return preview
    }

    private func agentName(_ agentId: String) async -> String? {
        struct Named: Decodable { let name: String }
        let agent: Named? = try? await get("/agents/\(agentId)")
        return agent?.name
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw Failure.undecodable }
        var request = URLRequest(url: url, timeoutInterval: Self.timeout)
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Request-Id")
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch { throw Failure.unreachable }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Failure.status(status) }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw Failure.undecodable }
    }
}
