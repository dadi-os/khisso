import Foundation
import Testing
@testable import Khisso

/// The field's nine pools follow Thaali's recipe and its drift keyframes, out of step with each other.
struct FieldBloomTests {
    @Test func theRecipeIsThaalis() {
        let pools = FieldBloom.pools
        #expect(pools.count == 9)
        #expect(pools.map(\.drift).allSatisfy { (23...43).contains($0) } && Set(pools.map(\.drift)).count == 9)
        #expect(pools.map(\.strength).max() == 0.28 && pools.map(\.strength).min() == 0.15)
    }

    @Test func aPoolPlaysTheKeyframesForwardThenBackFromItsPhase() {
        let rest = FieldBloom.Pool(x: 0.5, y: 0.5, size: 0.5, hue: .sage, strength: 0.2, drift: 40, phase: 0)
        let atRest = FieldBloom.cycle(rest)
        #expect(atRest.from.x == 0 && atRest.legs.map(\.x) == [0.05, -0.04, 0.05, 0] && atRest.legs.map(\.scale) == [1.07, 0.96, 1.07, 1])
        let late = FieldBloom.cycle(FieldBloom.Pool(x: 0.5, y: 0.5, size: 0.5, hue: .sage, strength: 0.2, drift: 40, phase: -45))
        #expect(late.from.x == -0.04 && late.legs.map(\.x) == [0.05, 0, 0.05, -0.04], "45 s into an 80 s cycle is the third leg")
    }

    @Test func thePoolsStartAtDifferentPointsOrSpeeds() {
        let starts = FieldBloom.pools.map { "\($0.drift) \(FieldBloom.cycle($0).legs[0].x)" }
        #expect(Set(starts).count == 9)
    }
}
