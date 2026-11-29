import Foundation
import SwiftUI
import Testing
@testable import Khisso

/// The Agents list opens threads at once from messages it already holds, keeps them current from Hath's stream, and marks a
/// thread read from its hold menu through the newest message.
@Suite(.serialized) struct AgentsHistoryTests {
    /// Answers GET /threads, GET /agents/:id/messages (seq 1 and 2) and POST /agents/:id/read.
    private final class Hath: URLProtocol {
        nonisolated(unsafe) static var reads: [String] = []
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let path = request.url?.path ?? ""
            let body: String
            if path == "/threads" {
                body = #"{"threads":[{"agent_id":"a","agent_name":"A","last_message":"two","last_at":"2026-11-28T10:00:00Z","from_user":false,"unread":2,"read_seq":null},{"agent_id":"b","agent_name":"B","last_message":"hi","last_at":"2026-11-28T09:00:00Z","from_user":false,"unread":0,"read_seq":null}]}"#
            } else if path.hasSuffix("/messages") {
                let agent = path.split(separator: "/")[1]
                body = #"{"messages":[{"seq":1,"from_agent_id":"\#(agent)","to_agent_id":null,"content":"one","kind":"message","created_at":"2026-11-28T09:00:00Z"},{"seq":2,"from_agent_id":"\#(agent)","to_agent_id":null,"content":"two","kind":"message","created_at":"2026-11-28T10:00:00Z"}]}"#
            } else {
                Self.reads.append(path)
                body = #"{"agent_id":"a","read_seq":2,"unread":0}"#
            }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    @MainActor
    private func store() async -> ThreadsStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Hath.self]
        let store = ThreadsStore(hath: HathClient(session: URLSession(configuration: configuration)))
        await store.load()
        return store
    }

    @MainActor
    @Test func theNewestThreadsAreReadAheadSoTheyOpenAtOnce() async {
        let store = await store()
        await store.warmHistories()
        #expect(store.history["a"]?.map(\.seq) == [1, 2])
        #expect(store.history["b"]?.map(\.seq) == [1, 2])
    }

    @MainActor
    @Test func aLiveMessageJoinsTheHeldHistoryOnce() async throws {
        let store = await store()
        await store.preloadThread(agentId: "a")
        let json = #"{"seq":3,"from_agent_id":"a","to_agent_id":null,"content":"three","kind":"message","created_at":"2026-11-28T11:00:00Z"}"#
        let message = try ServiceJSON.decoder.decode(DurableMessage.self, from: Data(json.utf8))
        await store.apply(.message(agentId: "a", message: message))
        await store.apply(.message(agentId: "a", message: message))
        #expect(store.history["a"]?.map(\.seq) == [1, 2, 3])
    }

    @MainActor
    @Test func markReadFromTheListMarksThroughTheNewestMessage() async {
        Hath.reads = []
        let store = await store()
        await store.markAllRead(agentId: "a")
        #expect(Hath.reads == ["/agents/a/read"])
        #expect(store.threads.first { $0.agentId == "a" }?.unread == 0)
    }
}
