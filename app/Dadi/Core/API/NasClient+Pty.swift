import Foundation

extension NasClient {
    /// What Nas says in a text frame when the shell ends.
    private struct Closed: Decodable {
        let type: String
    }

    /// GET /web/tabs/:id/pty?cols&rows, upgraded to a websocket: attaches to a terminal tab's shell. Binary frames are
    /// the shell's output, the first a replay; the text frame `{"type":"closed"}` says the shell ended. A refusal before
    /// the upgrade (409 `terminal_gone`) is ``PtyFault/gone``; anything else that ends the socket is `unreachable`.
    /// The read-only simulator mode never opens it: a websocket passes the guard that refuses writes, and an attached
    /// screen resizes the shell for everyone.
    func pty(tab id: String, cols: Int, rows: Int) async throws -> PtyLink {
        #if DEBUG
        if let scripted = PtyLink.scripted { return try await scripted(id, cols, rows) }
        #endif
        #if DEBUG && targetEnvironment(simulator)
        if LiveReadOnly.active { throw PtyFault.unreachable("Terminals stay closed in read-only mode.") }
        #endif
        var components = URLComponents(url: client.baseURL, resolvingAgainstBaseURL: false)!
        components.scheme = client.baseURL.scheme == "https" ? "wss" : "ws"
        components.percentEncodedPath = "/web/tabs/\(id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id)/pty"
        components.queryItems = [URLQueryItem(name: "cols", value: String(cols)), URLQueryItem(name: "rows", value: String(rows))]
        let socket = try client.transport.session().webSocketTask(with: components.url!)
        socket.maximumMessageSize = 8 << 20
        socket.resume()
        let (events, continuation) = AsyncThrowingStream<PtyEvent, Error>.makeStream()
        let reader = Task {
            do {
                while true {
                    switch try await socket.receive() {
                    case .data(let bytes):
                        continuation.yield(.output(bytes))
                    case .string(let text):
                        guard (try? JSONDecoder().decode(Closed.self, from: Data(text.utf8)))?.type == "closed" else { continue }
                        continuation.yield(.ended)
                        continuation.finish()
                        return
                    @unknown default:
                        continue
                    }
                }
            } catch {
                let refused = (socket.response as? HTTPURLResponse)?.statusCode == 409
                continuation.finish(throwing: refused ? PtyFault.gone : PtyFault.unreachable(error.localizedDescription))
            }
        }
        continuation.onTermination = { _ in
            reader.cancel()
            socket.cancel(with: .goingAway, reason: nil)
        }
        return PtyLink(
            events: events,
            send: { try await socket.send(.data($0)) },
            resize: { cols, rows in try await socket.send(.string(#"{"type":"resize","cols":\#(cols),"rows":\#(rows)}"#)) },
            close: { continuation.finish() }
        )
    }
}
