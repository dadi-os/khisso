import Foundation
import Testing
@testable import Khisso

@Suite struct ThreadOpeningTests {
    /// Answers `GET /threads` with one unread thread and refuses every write, as read-only live mode does.
    private final class ReadOnlyHath: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let refused = request.httpMethod != "GET"
            let body = refused
                ? #"{"error":{"type":"read_only_live_mode","message":"Read-only live mode."}}"#
                : #"{"threads":[{"agent_id":"a","agent_name":"A","last_message":"hi","last_at":"2026-11-28T10:00:00Z","from_user":false,"unread":1,"read_seq":null}]}"#
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: refused ? 403 : 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    @MainActor
    @Test func refusedReadMarkLeavesTheAgentsIntact() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReadOnlyHath.self]
        let hath = HathClient(session: URLSession(configuration: configuration))
        let store = ThreadsStore(hath: hath)
        await store.load()
        await store.markRead(agentId: "a", through: 5)
        #expect(store.error == nil)
        #expect(store.sideProblem?.contains("Couldn't mark a read") == true)
        #expect(store.threads.count == 1)
    }

    @Test func threadOpensAtItsNewestMessageWithoutAnInitialScrollPosition() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: app.appending(path: "Dadi/Features/Thread/ThreadView.swift"), encoding: .utf8)
        #expect(!source.contains("ScrollPosition(edge:"), "a scroll position set to the bottom before first layout blanks a preloaded thread")
        #expect(source.contains(".defaultScrollAnchor(.bottom)"))
    }
}
