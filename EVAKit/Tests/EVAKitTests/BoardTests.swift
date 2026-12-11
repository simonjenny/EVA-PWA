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

@MainActor
final class NearbyTests: XCTestCase {
    private func nearbyClient() -> EFAClient {
        EFAClient { url in
            try fixture(url.absoluteString.contains("XML_COORD_REQUEST") ? "coord" : "dm")
        }
    }

    func test_nearbyShownOnlyWhenNotConfigured() async throws {
        let board = NearbyBoard(client: nearbyClient())
        await board.update(lat: 47.5474, lon: 7.5895, configured: [], maxDepartures: 3)
        XCTAssertTrue(board.stop?.id == "51000300")
        await board.update(lat: 47.5474, lon: 7.5895, configured: [Stop(stopId: "51000300", stopName: "Basel SBB")], maxDepartures: 3)
        XCTAssertNil(board.stop)
        await board.update(lat: nil, lon: nil, configured: [], maxDepartures: 3)
        XCTAssertNil(board.stop)
    }

    func test_nearbyLoadsDeparturesWhenExpandedAndLimits() async throws {
        let board = NearbyBoard(client: nearbyClient())
        await board.update(lat: 47.5, lon: 7.5, configured: [], maxDepartures: 2)
        XCTAssertTrue(board.departures.isEmpty, "nicht aufgeklappt = kein Abruf")
        await board.toggle(maxDepartures: 2)
        XCTAssertTrue(board.expanded)
        XCTAssertTrue(board.departures.count == 2)
        XCTAssertNil(board.error)
    }
}

@MainActor
final class BoardTests: XCTestCase {
    func test_failureKeepsLastKnownState() async throws {
        nonisolated(unsafe) var fail = false
        let c = EFAClient { _ in if fail { throw EFAError.offline }; return try fixture("dm") }
        let board = DepartureBoard(client: c)
        let stop = Stop(stopId: "51000001", stopName: "Aeschenplatz")
        await board.fetch(stop, maxDepartures: 5)
        let before = board.state(for: stop)
        XCTAssertFalse(before.departures.isEmpty)
        fail = true
        await board.fetch(stop, maxDepartures: 5)
        let after = board.state(for: stop)
        XCTAssertTrue(after.departures == before.departures)
        XCTAssertTrue(after.fetchedAt == before.fetchedAt)
        XCTAssertTrue(after.error != nil)
        XCTAssertFalse(after.loading)
    }

    func test_filtersAndLimitApply() async throws {
        let board = DepartureBoard(client: client(fixture: "dm"))
        let stop = Stop(stopId: "51000001", stopName: "A", filters: [StopFilter(line: "zzz", direction: "")])
        await board.fetch(stop, maxDepartures: 5)
        XCTAssertTrue(board.state(for: stop).departures.isEmpty)
        let open = Stop(stopId: "51000001", stopName: "A")
        await board.fetch(open, maxDepartures: 2)
        XCTAssertTrue(board.state(for: open).departures.count == 2)
    }
}

@MainActor
final class ImportTests: XCTestCase {
    func test_replaceStopsDedupesByStopId() {
        let store = SettingsStore(persistence: SettingsPersistence(suiteName: "test-import-\(UUID().uuidString)"))
        store.addStop(stopId: "old", stopName: "Old")
        store.replaceStops([Stop(stopId: "1", stopName: "A"), Stop(stopId: "1", stopName: "A2"), Stop(stopId: "2", stopName: "B")])
        XCTAssertEqual(store.stops.map(\.stopId), ["1", "2"])
        XCTAssertEqual(store.stops.first?.stopName ?? "", "A")
    }
}
