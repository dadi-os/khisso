import Foundation
import Testing
@testable import Khisso

/// Search in a thread finds messages by their reading text, newest first, and knows where the unread run begins.
@Suite struct ThreadSearchTests {
    private func message(_ seq: Int, _ content: String, mine: Bool = false) -> DurableMessage {
        DurableMessage(seq: seq, fromAgentId: mine ? nil : "a", toAgentId: mine ? "a" : nil, content: content, kind: nil, status: nil, createdAt: .now)
    }

    @Test func matchesReadTheTextNotTheMarkdown() {
        let thread = [message(1, "The **Spotify** charge"), message(2, "Thanks", mine: true), message(3, "spotify renews [monthly](https://x.test)")]
        #expect(ThreadSearch.matches(in: thread, for: "SPOTIFY") == [1, 3])
        #expect(ThreadSearch.matches(in: thread, for: "monthly") == [3])
        #expect(ThreadSearch.matches(in: thread, for: "https") == [])
        #expect(ThreadSearch.matches(in: thread, for: "  ") == [])
    }

    @Test func aRepeatedSearchWalksBackThenWraps() {
        #expect(ThreadSearch.next(after: nil, in: [1, 4, 9]) == 9)
        #expect(ThreadSearch.next(after: 9, in: [1, 4, 9]) == 4)
        #expect(ThreadSearch.next(after: 1, in: [1, 4, 9]) == 9)
        #expect(ThreadSearch.next(after: nil, in: []) == nil)
    }

    @Test func theFirstUnreadIsTheAgentsFirstMessageAfterTheReadMark() {
        let thread = [message(1, "a"), message(2, "mine", mine: true), message(3, "b"), message(4, "c")]
        #expect(ThreadSearch.firstUnread(in: thread, after: 1) == 3)
        #expect(ThreadSearch.firstUnread(in: thread, after: 4) == nil)
    }
}
