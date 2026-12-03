import Foundation
import SwiftUI
import Testing
@testable import Khisso

/// The Agents list opens threads at once from the newest page it already holds, counts live messages per thread so the open
/// one reads again, and marks a thread read from its hold menu through the newest message.
@Suite(.serialized) struct AgentsHistoryTests {
    /// Answers GET /threads, GET /agents/:id/thread (messages 1 and 2 with a block between), GET /agents/:id/messages and
    /// POST /agents/:id/read.
    private final class Hath: URLProtocol {
        nonisolated(unsafe) static var reads: [String] = []
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let path = request.url?.path ?? ""
            let body: String
            if path == "/threads" {
                body = #"{"threads":[{"agent_id":"a","agent_name":"A","last_message":"two","last_at":"2026-11-28T10:00:00Z","from_user":false,"unread":2,"read_seq":null},{"agent_id":"b","agent_name":"B","last_message":"hi","last_at":"2026-11-28T09:00:00Z","from_user":false,"unread":0,"read_seq":null}]}"#
            } else if path.hasSuffix("/thread") {
                let agent = path.split(separator: "/")[1]
                body = #"{"items":[{"type":"message","message":{"id":"m1","seq":1,"from_agent_id":"\#(agent)","to_agent_id":null,"content":"one","kind":"message","created_at":"2026-11-28T09:00:00Z"}},{"type":"work","id":"work-1","from_at":"2026-11-28T09:00:01Z","to_at":"2026-11-28T09:01:00Z","active_ms":59000,"tool_calls":0,"usage":{"calls":1,"input_tokens":1,"output_tokens":1,"cache_write":0,"cache_read":0},"running":false,"failed":false,"entries":[{"ord":0,"at":"2026-11-28T09:01:00Z","type":"turn","thinking":null,"text":"ok","calls":[]}],"in_flight":null},{"type":"message","message":{"id":"m2","seq":2,"from_agent_id":"\#(agent)","to_agent_id":null,"content":"two","kind":"message","created_at":"2026-11-28T10:00:00Z"}}],"next_before":null}"#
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
        #expect(store.history["a"]?.messages.map(\.seq) == [1, 2])
        #expect(store.history["b"]?.items.map(\.id) == ["m1", "work-1", "m2"])
    }

    @MainActor
    @Test func aLiveMessageAsksItsOpenThreadToReadAgain() async throws {
        let store = await store()
        let json = #"{"seq":3,"from_agent_id":"a","to_agent_id":null,"content":"three","kind":"message","created_at":"2026-11-28T11:00:00Z"}"#
        let message = try ServiceJSON.verbatim.decode(DurableMessage.self, from: Data(json.utf8))
        await store.apply(.message(agentId: "a", message: message))
        await store.apply(.message(agentId: "a", message: message))
        #expect(store.messageChanges["a"] == 2 && store.messageChanges["b"] == nil)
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
