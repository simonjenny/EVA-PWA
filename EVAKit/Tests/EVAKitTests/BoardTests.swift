import Foundation
import XCTest
@testable import EVAKit

final class GeoTests: XCTestCase {
    func test_formatDistance() {
        XCTAssertNil(Geo.formatDistance(km: nil))
        XCTAssertEqual(Geo.formatDistance(km: 0.35), "350 m")
        XCTAssertEqual(Geo.formatDistance(km: 1.234), "1.2 km")
    }

    func test_haversineBaselZurichRoughly() {
        let d = Geo.haversineKm(47.5596, 7.5886, 47.3769, 8.5417)
        XCTAssertTrue((d - 74).magnitude < 3, "\(d)")
    }

    func test_sortedPutsMissingCoordsLastAndKeepsOrderWithoutLocation() {
        let near = Stop(stopId: "1", stopName: "near", lat: 47.56, lon: 7.59)
        let far = Stop(stopId: "2", stopName: "far", lat: 47.38, lon: 8.54)
        let none = Stop(stopId: "3", stopName: "none")
        XCTAssertEqual(Geo.sorted([none, far, near], lat: 47.5596, lon: 7.5886).map(\.stopId), ["1", "2", "3"])
        XCTAssertEqual(Geo.sorted([none, far, near], lat: nil, lon: nil).map(\.stopId), ["3", "2", "1"])
    }
}

final class GroupingTests: XCTestCase {
    private func dep(_ line: String, _ dir: String, _ cd: Int) -> Departure {
        Departure(countdown: cd, servingLine: ServingLine(number: line, direction: dir))
    }

    func test_sameDirectionUsesFirstWord() {
        XCTAssertTrue(DepartureGrouping.isSameDirection("Weil am Rhein Bahnhof", "Weil am Rhein Zentrum"))
        XCTAssertTrue(DepartureGrouping.isSameDirection("Basel, SBB", "Basel Bad Bf"))
        XCTAssertFalse(DepartureGrouping.isSameDirection("Ziegelhof", "Zoo"))
        XCTAssertTrue(DepartureGrouping.isSameDirection("Rie", "Rie"))
        XCTAssertFalse(DepartureGrouping.isSameDirection("", "Basel"))
        XCTAssertTrue(DepartureGrouping.isSameDirection("", ""))
    }

    func test_groupsMax2PerLineAndMergesSimilarDirections() {
        let deps = [dep("10", "Basel SBB", 2), dep("S3", "Olten", 3), dep("10", "Basel Bad", 5),
                    dep("10", "Dornach", 7), dep("S3", "Liestal", 9)]
        let g = DepartureGrouping.group(deps)
        XCTAssertEqual(g.map { $0.departure.servingLine?.number }, ["10", "S3", "S3"])
        XCTAssertEqual(g[0].times.count, 2, "Basel SBB + Basel Bad zusammengefasst")
        XCTAssertEqual(g[0].times.map(\.countdown), [2, 5])
    }
}
