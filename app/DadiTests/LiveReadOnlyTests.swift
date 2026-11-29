#if DEBUG && targetEnvironment(simulator)
import Testing
@testable import Khisso

@Suite struct LiveReadOnlyTests {
    @Test(arguments: ["GET", "get", "HEAD"])
    func readsPass(method: String) {
        #expect(LiveReadOnly.allows(method: method, host: "hath.dadi", path: "/threads"))
    }

    @Test(arguments: ["POST", "PUT", "PATCH", "DELETE", "OPTIONS"])
    func writesAreRefused(method: String) {
        #expect(!LiveReadOnly.allows(method: method, host: "hath.dadi", path: "/messages"))
        #expect(!LiveReadOnly.allows(method: method, host: "yaad.dadi", path: "/planner/tasks/done"))
        #expect(!LiveReadOnly.allows(method: method, host: "chaavi.dadi", path: "/v1/items/x/reveal"))
    }

    @Test func onlyYaadsPlannerQueriesMayPost() {
        #expect(LiveReadOnly.allows(method: "POST", host: "yaad.dadi", path: "/planner/plans"))
        #expect(LiveReadOnly.allows(method: "POST", host: "yaad.dadi", path: "/planner/tasks"))
        #expect(!LiveReadOnly.allows(method: "POST", host: "hath.dadi", path: "/planner/plans"))
        #expect(!LiveReadOnly.allows(method: "PUT", host: "yaad.dadi", path: "/planner/plans"))
    }
}
#endif
