import Foundation
import os

/// The URLSession every service client sends through, owned by the connection and replaceable underneath them: a node
/// restart swaps the session here, so the clients, the stores built on them and the views keep their identity, and the
/// next request simply goes through the new node. A request already in flight on the old session fails as an ordinary error.
final class Transport: Sendable {
    private let current: OSAllocatedUnfairLock<URLSession>

    init(session: URLSession) {
        current = OSAllocatedUnfairLock(initialState: session)
    }

    /// The session requests go through now.
    var session: URLSession { current.withLock { $0 } }

    /// Sends later requests through `session`.
    func replace(with session: URLSession) {
        current.withLock { $0 = session }
    }
}
