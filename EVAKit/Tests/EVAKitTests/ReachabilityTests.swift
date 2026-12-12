import Foundation
import Testing
@testable import EVAKit

@Suite struct ReachabilityTests {
    private func dep(_ line: String, _ min: Int) -> Departure {
        Departure(stopID: "1", countdown: min, servingLine: ServingLine(number: line, direction: "X"))
    }

    @Test func walkMinutes() {
        #expect(Reachability.walkMinutes(km: 0.35) == 6)   // 350 m × 1.3 / 5 km/h = 5.46 → 6
        #expect(Reachability.walkMinutes(km: 0.01) == 1)
        #expect(Reachability.walkMinutes(km: 2.5) == nil)  // zu weit zu Fuss
        #expect(Reachability.walkMinutes(km: nil) == nil)
    }

    @Test func keepsLastMissedPerLineAndAllReachable() {
        let deps = [dep("6", 1), dep("6", 3), dep("6", 8), dep("8", 2), dep("8", 9)]
        let out = Reachability.arrange(deps, walkMinutes: 5, fetchedAt: nil)
        #expect(out.map(\.countdown) == [3, 8, 2, 9]) // 6: nur die 3 (letzte verpasste) + 8; 8: die 2 + 9
    }

    @Test func noWalkTimeLeavesBoardUntouched() {
        let deps = [dep("6", 1), dep("6", 3)]
        #expect(Reachability.arrange(deps, walkMinutes: nil, fetchedAt: nil) == deps)
    }
}
