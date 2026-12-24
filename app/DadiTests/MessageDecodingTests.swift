import Foundation
import Testing
@testable import Khisso

struct MessageDecodingTests {
    /// The shape GET /agents/:id/messages answers with: a message's files are `file://` links in its text.
    @Test func decodesAMessage() throws {
        let json = """
        {"messages":[{"id":"6d5b2030","seq":26272,"from_agent_id":"finance-specialist","to_agent_id":null,"content":"Venmo: kept.","kind":"message","created_at":"2026-11-17T19:14:55.568Z"}]}
        """
        struct Response: Decodable { let messages: [DurableMessage] }
        let message = try ServiceJSON.verbatim.decode(Response.self, from: Data(json.utf8)).messages[0]
        #expect(message.seq == 26272)
        #expect(!message.fromUser && message.reminderTitle == nil)
    }

    /// A reminder firing carries its plain title as `reminder_title`.
    @Test func decodesAReminderTitle() throws {
        let json = #"{"seq":3,"from_agent_id":"a","to_agent_id":"a","content":"note","kind":"reminder","reminder_title":"Weekly content batch","created_at":"2026-11-17T19:14:55.568Z"}"#
        let message = try ServiceJSON.verbatim.decode(DurableMessage.self, from: Data(json.utf8))
        #expect(message.kind == .reminder && message.reminderTitle == "Weekly content batch")
    }

    /// A thread page as Hath answers with it (trimmed from GET /agents/career-manager/thread, 2026-12-18): a work block whose
    /// arrivals are Hath's own `helper_result` and `watch` reports must decode, or the whole thread fails to open.
    @Test func decodesHathsReportsInAThreadPage() throws {
        func block(_ id: String, seq: Int, kind: String) -> String {
            """
            {"type":"work","id":"\(id)","from_at":"2026-12-14T18:22:48.010Z","to_at":"2026-12-15T22:42:29.477Z","active_ms":202743,"tool_calls":30,"usage":{"calls":22,"input_tokens":88,"output_tokens":28945,"cache_write":590324,"cache_read":1050970},"running":false,"failed":false,"entries":[{"ord":7,"at":"2026-12-14T22:28:29.210Z","type":"message","message":{"id":"4b3cffd3","seq":\(seq),"kind":"\(kind)","from_agent_id":"career-manager","to_agent_id":"career-manager","content":"Helper finished (task/browser/ff65546d):\\ndone.","reminder_title":null,"created_at":"2026-12-14T22:28:29.210Z"}}],"in_flight":null}
            """
        }
        let json = #"{"items":[\#(block("work-1", seq: 32967, kind: "helper_result")),\#(block("work-2", seq: 33163, kind: "watch")),\#(block("work-3", seq: 33200, kind: "tool_result")),\#(block("work-4", seq: 33201, kind: "failure"))],"next_before":null}"#
        let page = try ServiceJSON.verbatim.decode(ThreadPage.self, from: Data(json.utf8))
        #expect(page.items.count == 4)
    }

    /// An agent from GET /agents (trimmed, 2026-12-18): a helper task with a status Khisso does not read (`asleep`) and the
    /// fields it ignores (`description`, `icon`, `running`).
    @Test func decodesAnAgentWithATask() throws {
        let json = #"{"agents":[{"id":"ibio-150-specialist","name":"ibio-150-specialist","system_prompt":"x","description":"Owns: IBIO 150.","icon":"leaf","parent_agent_id":"education-specialist","active":true,"created_at":"2026-09-30T01:52:01.486Z","updated_at":"2026-12-17T23:09:57.663Z","running":{"working":false,"waiting_on":null},"sessions":{"tasks":[{"id":"task/terminal/fe65433c","kind":"terminal","status":"asleep","purpose":"Read-only","current":"","last_activity":"2026-12-18T12:40:31.044576272Z"}]},"presence":{"state":"idle","activity":null,"waiting_on":[],"since":null}}]}"#
        let agents = try HathClient.agents(from: Data(json.utf8))
        #expect(agents[0].sessions.tasks.map(\.id) == ["task/terminal/fe65433c"] && agents[0].presence.state == .idle)
    }

    @Test func namesTheMissingKey() {
        struct Needs: Decodable { let seq: Int }
        do { _ = try ServiceJSON.decoder.decode(Needs.self, from: Data("{}".utf8)) } catch let error as DecodingError {
            #expect(ServiceClient.describe(error).contains("missing \"seq\""))
        } catch { Issue.record("not a decoding error") }
    }
}
