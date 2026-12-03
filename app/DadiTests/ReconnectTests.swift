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
        #expect(ReconnectPresentation.of(.failed, everOnline: false, elapsed: 0) == .splash)
    }

    @Test func aReturnShowsOnlyTheMarkForTheFirstEightSeconds() {
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: true, elapsed: 0) == .pulse)
        #expect(ReconnectPresentation.of(.connecting(detail: "dadi isn't answering"), everOnline: true, elapsed: 7.9) == .pulse)
    }

    @Test func afterTheDelayTheQuietLineSaysSo() {
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: true, elapsed: ReconnectPresentation.quietFor) == .line)
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: true, elapsed: 120) == .line)
    }

    @Test func aFailedAttemptOrPowerOffReturnsToTheMark() {
        #expect(ReconnectPresentation.of(.failed, everOnline: true, elapsed: 2) == .splash)
        #expect(ReconnectPresentation.of(.off, everOnline: true, elapsed: 0) == .splash)
    }

    @MainActor @Test func aStartThatFailsWaitsLongerEachTimeUpToFifteenSeconds() {
        #expect(Connection.startWait(after: .seconds(1)) == .seconds(2))
        #expect(Connection.startWait(after: .seconds(8)) == .seconds(15))
        #expect(Connection.startWait(after: .seconds(15)) == .seconds(15))
    }

    @MainActor @Test func powerOffIsRememberedAndPowerOnForgetsIt() {
        let was = Connection.poweredOff
        defer { Connection.poweredOff = was }
        let connection = Connection(showing: .failed)
        connection.powerOff()
        #expect(connection.state == .off && Connection.poweredOff)
        connection.reconnect()
        #expect(connection.state == .off, "only power brings an off connection back")
        connection.powerOn()
        #expect(!Connection.poweredOff && connection.state != .off)
    }
}
