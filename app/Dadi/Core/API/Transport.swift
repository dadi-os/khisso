import Foundation
import os

/// The URLSession every service client sends through, owned by the connection and replaceable underneath them: a node
/// restart swaps the session here, so the clients, the stores built on them and the views keep their identity, and the
/// next request simply goes through the new node. While no node runs (stopped, powered off) the transport is closed and a
/// request fails at once as not connected. A request already in flight when its node stops fails as an ordinary error.
final class Transport: Sendable {
    private let current: OSAllocatedUnfairLock<URLSession?>

    init(session: URLSession) {
        current = OSAllocatedUnfairLock(initialState: session)
    }

    /// The session requests go through now; throws not connected while the transport is closed.
    func session() throws -> URLSession {
        guard let session = current.withLock({ $0 }) else { throw URLError(.notConnectedToInternet) }
        return session
    }

    /// Sends later requests through `session`.
    func replace(with session: URLSession) {
        current.withLock { $0 = session }
    }

    /// Refuses later requests until `replace`: their node has stopped.
    func close() {
        current.withLock { $0 = nil }
    }
}
