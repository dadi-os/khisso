import Foundation
import Testing
@testable import Khisso
import UserNotifications

/// Answers each path with its own status and body, for the extension's two reads.
final class PushStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answers: [String: (status: Int, body: String)] = [:]
    nonisolated(unsafe) static var seen: [URL] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        Self.seen.append(url)
        guard let answer = Self.answers[url.path] else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    static func session(_ answers: [String: (status: Int, body: String)]) -> URLSession {
        self.answers = answers
        seen = []
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PushStub.self]
        return URLSession(configuration: config)
    }
}

extension Recorded {
/// The registration calls Hath's /push/devices routes expect.
struct PushRegistrationTests {
    @Test func registeringPostsTheTokenEnvironmentAndName() async throws {
        let hath = HathClient(session: Recording.session(reply: #"{"registered":true,"push":"off"}"#))
        let answer = try await hath.registerPushDevice(PushDevice(token: "ab12cd", environment: .sandbox, name: "Ankur's iPhone"))
        #expect(answer == PushRegistered(registered: true, push: .off))
        #expect(Recording.seen.count == 1 && Recording.seen[0].method == "POST" && Recording.seen[0].path == "/push/devices")
        let body = try #require(try JSONSerialization.jsonObject(with: Data(Recording.seen[0].body.utf8)) as? [String: String])
        #expect(body == ["token": "ab12cd", "environment": "sandbox", "name": "Ankur's iPhone"])
    }

    @Test func aProductionBuildSaysProduction() throws {
        let body = try JSONEncoder().encode(PushDevice(token: "ab", environment: .production, name: "x"))
        #expect(String(decoding: body, as: UTF8.self).contains(#""environment":"production""#))
    }

    @Test func thisBuildIsSandboxWhenItIsADebugBuild() {
        #if DEBUG
        #expect(PushEnvironment.current == .sandbox)
        #else
        #expect(PushEnvironment.current == .production)
        #endif
    }

    @Test func unregisteringDeletesTheTokenPath() async throws {
        let hath = HathClient(session: Recording.session(reply: #"{"removed":true}"#))
        try await hath.removePushDevice(token: "ab12cd")
        #expect(Recording.seen.count == 1 && Recording.seen[0].method == "DELETE" && Recording.seen[0].path == "/push/devices/ab12cd")
    }

    @Test func aRefusedRegistrationThrowsHathsMessage() async {
        let hath = HathClient(session: Recording.session(status: 400, reply: #"{"error":{"type":"invalid_request","message":"token must be the hex APNs device token"}}"#))
        await #expect(throws: ServiceError.self) { try await hath.registerPushDevice(PushDevice(token: "zz", environment: .sandbox, name: "x")) }
    }

    @Test func aTokenIsLowerCaseHex() {
        #expect(Push.hex(Data([0x00, 0xAB, 0x0F, 0xFF])) == "00ab0fff")
    }
}
}

/// What an APNs push carries, read from its `userInfo`.
struct PushPayloadTests {
    @Test func anAlertNamesTheAgentAndTheSeq() {
        let alert: [AnyHashable: Any] = ["aps": ["alert": ["title": "dadi", "body": "New message"], "mutable-content": 1, "thread-id": "finance"], "agent_id": "finance", "seq": 42]
        #expect(PushPayload(userInfo: alert) == .message(agentId: "finance", seq: 42))
    }

    @Test func aClearNamesTheThreadAndHowFarItIsRead() {
        let clear: [AnyHashable: Any] = ["aps": ["content-available": 1], "clear": ["agent_id": "finance", "read_seq": 40]]
        #expect(PushPayload(userInfo: clear) == .clear(agentId: "finance", readSeq: 40))
    }

    @Test func anotherNotificationNamesItsIdAndKind() {
        let alert: [AnyHashable: Any] = ["notification_id": "plan:p1:1796645370", "kind": "plan_soon"]
        #expect(PushPayload(userInfo: alert) == .notice(id: "plan:p1:1796645370", kind: .planSoon, agentId: nil))
        #expect(PushPayload(userInfo: ["notification_id": "x", "kind": "something_new"]) == nil)
    }

    @Test func inFrontOnlyWhatTheScreenAlreadySaysIsHeldBack() {
        #expect(NotificationDelegate.presentation(of: .message(agentId: "finance", seq: 1)).isEmpty)
        #expect(NotificationDelegate.presentation(of: .notice(id: "route:t", kind: .routeFailed, agentId: nil)).isEmpty)
        #expect(NotificationDelegate.presentation(of: .notice(id: "plan:p:1", kind: .planSoon, agentId: nil)) == [.banner, .list])
        #expect(NotificationDelegate.presentation(of: nil) == [.banner, .list])
        #expect(LocalNotice.request(key: "rsvp", title: "Couldn’t save", body: "x").identifier == "failure.rsvp")
    }

    @Test func somethingElseIsNothing() {
        #expect(PushPayload(userInfo: ["aps": ["alert": "x"]]) == nil)
        #expect(PushPayload(userInfo: ["agent_id": "finance"]) == nil)
        #expect(PushPayload(userInfo: ["clear": ["agent_id": "finance"]]) == nil)
    }
}

/// Hath's preview rule (`previewOf`), ported.
struct MessagePreviewTests {
    @Test func marksAreDroppedAndLinksAndCodeReducedToTheirText() {
        #expect(MessagePreview.of("**Rent** is *due* on [Friday](https://x.example/a) and `code`") == "Rent is due on Friday and code")
        #expect(MessagePreview.of("![a chart](file://Inbox/c.png) here") == "a chart here")
    }

    @Test func blockMarksGoAndWhitespaceCollapses() {
        #expect(MessagePreview.of("# Title\n\n- one\n- two\n\n1. three\n> quoted") == "Title one two three quoted")
        #expect(MessagePreview.of("```swift\nlet x = 1\n```\nafter") == "let x = 1 after")
    }

    @Test func nothingLeftIsEmpty() {
        #expect(MessagePreview.of("  \n ** \n") == "")
    }

    @Test func aLongMessageIsCutAtTwoHundredWithAnEllipsis() {
        let preview = MessagePreview.of(String(repeating: "word ", count: 100))
        #expect(preview.utf16.count == MessagePreview.limit)
        #expect(preview.hasSuffix("…"))
        #expect(MessagePreview.of(String(repeating: "a", count: 200)).count == 200)
    }
}

/// Which delivered notifications a read thread removes.
struct NotificationClearTests {
    private func delivered(_ id: String, _ agent: String, _ seq: Int) -> NotificationClear.Delivered {
        .init(identifier: id, payload: .message(agentId: agent, seq: seq))
    }

    @Test func onlyThatThreadsNotificationsThroughTheReadSeqGo() {
        let all = [delivered("a", "finance", 5), delivered("b", "finance", 9), delivered("c", "finance", 10), delivered("d", "school", 3), .init(identifier: "e", payload: nil)]
        #expect(NotificationClear.identifiers(in: all, agentId: "finance", readSeq: 9) == ["a", "b"])
        #expect(NotificationClear.identifiers(in: all, agentId: "school", readSeq: 2).isEmpty)
    }
}

/// The extension's reads: the message by its seq, the agent's name, and the stable code when it cannot.
extension Recorded {
struct NotificationFetchTests {
    private let messages = #"{"messages":[{"id":"m","seq":7,"from_agent_id":"finance","to_agent_id":null,"content":"**Rent** is [due](https://x.example)","kind":null,"created_at":"2026-12-01T10:00:00.000Z"}]}"#

    @Test func theMessageBecomesTheAgentsNameOverItsPreview() async throws {
        let fetch = NotificationFetch(session: PushStub.session(["/agents/finance/messages": (200, messages), "/agents/finance": (200, #"{"id":"finance","name":"Finance"}"#)]))
        let content = try await fetch.content(agentId: "finance", seq: 7)
        #expect(content == .init(title: "Finance", body: "Rent is due"))
        let asked = try #require(PushStub.seen.first { $0.path == "/agents/finance/messages" })
        #expect(asked.query?.contains("since_seq=6") == true && asked.query?.contains("limit=1") == true)
    }

    @Test func aNameThatCannotBeReadLeavesTheId() async throws {
        let fetch = NotificationFetch(session: PushStub.session(["/agents/finance/messages": (200, messages)]))
        #expect(try await fetch.content(agentId: "finance", seq: 7).title == "finance")
    }

    @Test func aDifferentSeqIsNotTheMessage() async {
        let fetch = NotificationFetch(session: PushStub.session(["/agents/finance/messages": (200, messages)]))
        await #expect(throws: NotificationFetch.Failure.messageMissing) { try await fetch.content(agentId: "finance", seq: 8) }
    }

    @Test func failuresCarryStableCodes() async {
        let down = NotificationFetch(session: PushStub.session([:]))
        await #expect(throws: NotificationFetch.Failure.unreachable) { try await down.content(agentId: "finance", seq: 7) }
        let broken = NotificationFetch(session: PushStub.session(["/agents/finance/messages": (500, "{}")]))
        await #expect(throws: NotificationFetch.Failure.status(500)) { try await broken.content(agentId: "finance", seq: 7) }
        let odd = NotificationFetch(session: PushStub.session(["/agents/finance/messages": (200, "[]")]))
        await #expect(throws: NotificationFetch.Failure.undecodable) { try await odd.content(agentId: "finance", seq: 7) }
        #expect(NotificationFetch.Failure.status(500).code == "notify_status" && NotificationFetch.Failure.messageMissing.code == "notify_message_missing")
    }
}
}

/// What a tap and a Reply on a notification do.
extension Recorded {
@MainActor struct PushResponseTests {
    private func push(status: Int = 200) -> Push {
        let hath = HathClient(session: Recording.session(status: status, reply: #"{"to_agent_id":"finance","content":"x","seq":8,"created_at":"2026-12-07T10:00:00.000Z"}"#))
        return Push(defaults: UserDefaults(suiteName: "PushResponseTests")!, direct: hath)
    }

    @Test func aTapOpensThatAgentsThread() async {
        let push = push()
        await push.handle(.init(identifier: "n", payload: .message(agentId: "finance", seq: 7), action: UNNotificationDefaultActionIdentifier, text: nil))
        #expect(push.opening == .thread("finance"))
    }

    @Test func aReplyPostsTheTextToTheAgentAsTheComposerDoes() async throws {
        let push = push()
        await push.handle(.init(identifier: "n", payload: .message(agentId: "finance", seq: 7), action: PushCategory.reply, text: "On it"))
        #expect(Recording.seen.count == 1 && Recording.seen[0].method == "POST" && Recording.seen[0].path == "/messages")
        let body = try #require(try JSONSerialization.jsonObject(with: Data(Recording.seen[0].body.utf8)) as? [String: String])
        #expect(body == ["to_agent_id": "finance", "content": "On it"])
        #expect(push.opening == nil)
    }

    @Test func aTapOnAPlanOpensThePlannerAndOnAnAgentsErrorItsThread() async {
        let push = push()
        await push.handle(.init(identifier: "n", payload: .notice(id: "plan:p:1", kind: .planSoon, agentId: nil), action: UNNotificationDefaultActionIdentifier, text: nil))
        #expect(push.opening == .planner)
        await push.handle(.init(identifier: "n", payload: .notice(id: "error:finance:t", kind: .agentError, agentId: "finance"), action: UNNotificationDefaultActionIdentifier, text: nil))
        #expect(push.opening == .thread("finance"))
    }

    @Test func aNotificationWithoutAPayloadDoesNothing() async {
        let push = push()
        await push.handle(.init(identifier: "n", payload: nil, action: UNNotificationDefaultActionIdentifier, text: nil))
        #expect(push.opening == nil && Recording.seen.isEmpty)
    }
}
}
