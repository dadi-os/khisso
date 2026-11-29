import Testing
@testable import Khisso

/// What the one Connection state looks like: the full screen only before the first connection, then a quiet state over Home.
@Suite struct ReconnectTests {
    @Test func onlineAndNotJoinedAddNothing() {
        #expect(ReconnectPresentation.of(.online, everOnline: true, elapsed: 0) == .none)
        #expect(ReconnectPresentation.of(.needsSetup, everOnline: false, elapsed: 0) == .none)
    }

    @Test func beforeTheFirstConnectionTheFullScreenStays() {
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: false, elapsed: 30) == .splash)
        #expect(ReconnectPresentation.of(.failed(message: "x"), everOnline: false, elapsed: 0) == .splash)
    }

    @Test func aReturnShowsOnlyTheMarkForTheFirstEightSeconds() {
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: true, elapsed: 0) == .pulse)
        #expect(ReconnectPresentation.of(.connecting(detail: "dadi isn't answering"), everOnline: true, elapsed: 7.9) == .pulse)
    }

    @Test func afterTheDelayTheQuietLineSaysSo() {
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: true, elapsed: ReconnectPresentation.quietFor) == .line)
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: true, elapsed: 120) == .line)
    }

    @Test func aRealFailureShowsTheCardOverHome() {
        #expect(ReconnectPresentation.of(.failed(message: "no route"), everOnline: true, elapsed: 2) == .failure("no route"))
    }
}
