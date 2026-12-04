import Foundation
import Testing
@testable import Khisso

/// A stand-in for a node: answers every request and notes which node ("a" or "b") it came through.
private final class FakeNode: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var seen: [String] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.seen.append("\(request.value(forHTTPHeaderField: "X-Node") ?? "?") \(request.url?.path ?? "")")
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"threads":[],"routing":false}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    static func session(_ node: String) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeNode.self]
        config.httpAdditionalHeaders = ["X-Node": node]
        return URLSession(configuration: config)
    }
}

/// A node restart swaps the transport underneath the clients; the stores keep their identity and reload through the new node.
@MainActor
@Suite(.serialized) struct TransportTests {
    @Test func aNodeReplacementKeepsTheStoresAndReloadsThroughTheNewNode() async {
        FakeNode.seen = []
        let transport = Transport(session: FakeNode.session("a"))
        let stores = DomainStores(services: Services(transport: transport), notices: Notices())
        let (threads, planner, chaavi) = (stores.threads, stores.planner, stores.chaavi)
        await threads.load()
        #expect(threads.loaded && FakeNode.seen == ["a /threads"])

        transport.replace(with: FakeNode.session("b"))
        #expect(stores.threads === threads && stores.planner === planner && stores.chaavi === chaavi)
        #expect(threads.loaded, "what was on screen stays while the node is replaced")

        let before = threads.connections
        await threads.reconnected()
        #expect(threads.connections == before + 1)
        #expect(FakeNode.seen.contains("b /threads") && !FakeNode.seen.dropFirst().contains("a /threads"))
    }

    @Test func everyClientReadsTheTransportAtRequestTime() async throws {
        FakeNode.seen = []
        let transport = Transport(session: FakeNode.session("a"))
        let services = Services(transport: transport)
        _ = try? await services.hath.threads()
        transport.replace(with: FakeNode.session("b"))
        _ = try? await services.hath.threads()
        #expect(FakeNode.seen == ["a /threads", "b /threads"])
    }

    /// Powering off closed the transport and invalidated the node's session, and the next request (an event stream
    /// reconnecting, a page's refresh) raised an Objective-C exception that ended the app. A stopped node's requests fail as
    /// not connected, twice over, and power on reopens it.
    @Test func requestsAfterTheNodeStopsFailQuietlyAndPowerOnReopens() async throws {
        FakeNode.seen = []
        let transport = Transport(session: FakeNode.session("a"))
        let services = Services(transport: transport)
        for node in ["b", "c"] {
            transport.close()
            await #expect(throws: URLError.self) { _ = try await services.hath.threads() }
            await #expect(throws: URLError.self) { _ = try await services.hath.health(timeout: 1) }
            transport.replace(with: FakeNode.session(node))
            _ = try await services.hath.threads()
        }
        #expect(FakeNode.seen == ["b /threads", "c /threads"])
    }
}
