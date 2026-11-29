import Foundation
import os
import Testing
@testable import Khisso

@Suite struct ReconnectingStreamTests {
    private struct Dropped: Error {}

    @Test func theWaitDoublesFromOneSecondAndStopsAtThirty() {
        var delay = ReconnectingStream<Void>.firstDelay
        var seen: [Int64] = []
        for _ in 0..<8 {
            seen.append(delay.components.seconds)
            delay = ReconnectingStream<Void>.next(after: delay)
        }
        #expect(seen == [1, 2, 4, 8, 16, 30, 30, 30])
    }

    @MainActor
    @Test func aDroppedStreamIsReopenedAndAnnouncedEachTime() async {
        let opens = OSAllocatedUnfairLock(initialState: 0)
        var connected = 0
        var received: [Int] = []
        var reasons: [String] = []
        let stream = ReconnectingStream<Int>(name: "Test") {
            let attempt = opens.withLock { $0 += 1; return $0 }
            return AsyncThrowingStream { continuation in
                continuation.yield(attempt)
                continuation.finish(throwing: Dropped())
            }
        }
        let task = Task { @MainActor in
            await stream.run(connected: { connected += 1 }, received: { received.append($0) }, dropped: { reasons.append($0) })
        }
        while opens.withLock({ $0 }) < 2 { await Task.yield() }
        task.cancel()
        await task.value
        #expect(connected >= 2)
        #expect(received.prefix(2) == [1, 2])
        #expect(reasons.first?.hasPrefix("Test live updates stopped") == true)
    }
}

@MainActor
@Suite struct EventStoresTests {
    private func stores() -> (ThreadsStore, AgentsStore) {
        let hath = HathClient(session: .shared)
        return (ThreadsStore(hath: hath), AgentsStore(hath: hath))
    }

    @Test func routerRunsOverlapAndTheRouterIsBusyWhileAnyIsInFlight() async {
        let (threads, _) = stores()
        await threads.apply(.routerStarted(runId: "a"))
        await threads.apply(.routerStarted(runId: "b"))
        await threads.apply(.routerFinished(runId: "a"))
        #expect(threads.routing)
        await threads.apply(.routerFailed(runId: "b", message: "no agent"))
        #expect(!threads.routing)
        #expect(threads.routerFailure?.message == "no agent")
    }

    @Test func aFailedWakeIsRemembered() async {
        let (_, agents) = stores()
        await agents.apply(.wakeActivity(agentId: "a", wakeId: "w", counts: WakeCounts(toolCalls: 2, messagesSent: 0, messagesReceived: 1)))
        #expect(agents.counts(of: "a")?.toolCalls == 2)
        await agents.apply(.schedulesChanged)
        #expect(agents.scheduleChanges == 1)
    }

    @Test func eachDomainIgnoresTheOthersEvents() async {
        let (threads, agents) = stores()
        await threads.apply(.schedulesChanged)
        await agents.apply(.routerStarted(runId: "a"))
        #expect(!threads.routing)
        #expect(agents.scheduleChanges == 0)
    }
}
