import Foundation
import Testing
@testable import Khisso

/// What the one Connection state looks like: the full screen only before the first connection, then a quiet state over Home.
@Suite struct ReconnectTests {
    @Test func connectedAndNotJoinedAddNothing() {
        #expect(ReconnectPresentation.of(.connected, everOnline: true, elapsed: 0) == .none)
        #expect(ReconnectPresentation.of(.needsSetup, everOnline: false, elapsed: 0) == .none)
    }

    @Test func beforeTheFirstConnectionTheFullScreenStays() {
        #expect(ReconnectPresentation.of(.connecting(detail: nil), everOnline: false, elapsed: 30) == .splash)
        #expect(ReconnectPresentation.of(.failed, everOnline: false, elapsed: 0) == .splash)
        #expect(ReconnectPresentation.of(.checking, everOnline: false, elapsed: 0) == .splash)
        #expect(ReconnectPresentation.of(.disconnected, everOnline: false, elapsed: 0) == .splash)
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

    @MainActor @Test func powerOffChecksTheTunnelRestsOffAndIsRemembered() async {
        let was = Connection.poweredOff
        defer { Connection.poweredOff = was }
        let connection = Connection(showing: .connected)
        connection.powerOff()
        #expect(connection.state == .checking && Connection.poweredOff)
        await connection.checkTunnel()
        #expect(connection.state == .off, "off never connects by itself")
        connection.connect()
        #expect(!Connection.poweredOff && connection.state != .off, "power brings it back")
    }
}

/// The stopped mark screen's composition: the mark and the power button under it end centred together.
@Suite struct ConnectingLayoutTests {
    @MainActor @Test func theMarkAndThePowerButtonAreCentredTogether() {
        let mark: CGFloat = 96, power: CGFloat = 112, gap: CGFloat = 24
        let lift = ConnectingView.markLift(power: power, gap: gap)
        let top = -mark / 2 - lift, bottom = mark / 2 + gap + power - lift
        #expect(abs((top + bottom) / 2) < 2, "the group's centre is the screen's centre")
    }
}

/// Every move of the connection's state machine, one event at a time.
@Suite struct ConnectionStateTests {
    typealias S = Connection.State

    @Test func aLaunchChecksTheTunnelOrAsksToJoin() {
        #expect(S.checking.next(on: .launched(joined: true)) == .checking)
        #expect(S.checking.next(on: .launched(joined: false)) == .needsSetup)
    }

    @Test func theCheckGoesStraightInOrRestsDown() {
        #expect(S.checking.next(on: .checked(up: true, poweredOff: false)) == .connected)
        #expect(S.checking.next(on: .checked(up: false, poweredOff: false)) == .disconnected)
        #expect(S.checking.next(on: .checked(up: false, poweredOff: true)) == .off)
        #expect(S.checking.next(on: .checked(up: true, poweredOff: true)) == .off, "powered off never goes in")
        #expect(S.connecting(detail: nil).next(on: .checked(up: false, poweredOff: false)) == .connecting(detail: nil), "a late check changes nothing")
    }

    @Test func powerOrTheMarkStartsAnAttemptFromAnyDownState() {
        for down in [S.disconnected, .failed, .off] { #expect(down.next(on: .connect) == .connecting(detail: nil)) }
        #expect(S.connected.next(on: .connect) == .connected)
        #expect(S.needsSetup.next(on: .connect) == .needsSetup)
    }

    @Test func anAttemptReachesDadiOrTimesOut() {
        #expect(S.connecting(detail: nil).next(on: .reached) == .connected)
        #expect(S.connecting(detail: "x").next(on: .timedOut) == .failed)
        #expect(S.connected.next(on: .timedOut) == .connected)
        #expect(S.off.next(on: .reached) == .off, "an answer while off does not turn it on")
    }

    @Test func aDropIsRetriedQuietly() {
        #expect(S.connected.next(on: .lost(detail: "quiet")) == .connecting(detail: "quiet"))
        #expect(S.disconnected.next(on: .lost(detail: "quiet")) == .disconnected)
    }

    @Test func powerOffChecksAgainAndForgetOrJoinResets() {
        for state in [S.connected, .connecting(detail: nil), .disconnected, .failed] { #expect(state.next(on: .poweredOff) == .checking) }
        #expect(S.needsSetup.next(on: .poweredOff) == .needsSetup)
        #expect(S.connected.next(on: .forgot) == .needsSetup)
        #expect(S.needsSetup.next(on: .joined) == .connecting(detail: nil))
    }
}
