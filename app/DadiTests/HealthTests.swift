import Foundation
import Testing
@testable import Khisso

/// The warning lights and which failures are told.
@MainActor struct HealthTests {
    private func warning(_ key: String, _ detail: String = "x") -> Health.Warning {
        .init(key: key, symbol: "bolt", label: key, detail: detail)
    }

    @Test func aLightIsUpdatedInPlaceAndPutOutByItsKey() {
        let health = Health()
        health.set(warning("threads"))
        health.set(warning("threads", "again"))
        #expect(health.lit == [warning("threads", "again")])
        health.clear("threads")
        #expect(health.lit.isEmpty)
    }

    @Test func offlineTheStreamsLightsStayDark() {
        let health = Health()
        health.set(warning(Health.streams + "Hath"))
        health.set(warning("notifications"))
        health.online = false
        #expect(health.lit == [warning("notifications")])
        health.online = true
        #expect(health.lit.count == 2)
    }

    @Test func cancellingIsNotAFailureToTell() {
        #expect(!LocalNotice.tells(CancellationError()))
        #expect(!LocalNotice.tells(URLError(.cancelled)))
        #expect(!LocalNotice.tells(VaultLock.Refused(reason: .cancelled, message: "")))
        #expect(LocalNotice.tells(URLError(.cannotConnectToHost)))
    }

    @Test func aRoutingFailureHathTellsIsNotToldTwice() {
        #expect(ThreadsStore.hathTells(ServiceError(status: 502, type: "dwar", message: "")))
        #expect(!ThreadsStore.hathTells(ServiceError(status: 409, type: "router_busy", message: "")))
        #expect(!ThreadsStore.hathTells(URLError(.cannotConnectToHost)))
    }
}
