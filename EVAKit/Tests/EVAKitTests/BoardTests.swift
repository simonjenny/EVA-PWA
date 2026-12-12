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

    func test_nearbySkipsConfiguredStops() async throws {
        let board = NearbyBoard(client: nearbyClient())
        await board.update(lat: 47.5474, lon: 7.5895, configured: [], maxDepartures: 3)
        XCTAssertTrue(board.stop?.id == "51000300")
        await board.update(lat: 47.5474, lon: 7.5895, configured: [Stop(stopId: "51000300", stopName: "Basel SBB")], maxDepartures: 3)
        XCTAssertNotEqual(board.stop?.id, "51000300", "konfigurierte Haltestelle wird übersprungen")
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
        final class Flag: @unchecked Sendable { var on = false }
        let fail = Flag()
        let c = EFAClient { _ in if fail.on { throw EFAError.offline }; return try fixture("dm") }
        let board = DepartureBoard(client: c)
        let stop = Stop(stopId: "51000001", stopName: "Aeschenplatz")
        await board.fetch(stop, maxDepartures: 5)
        let before = board.state(for: stop)
        XCTAssertFalse(before.departures.isEmpty)
        fail.on = true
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

final class TripTests: XCTestCase {
    func test_planTripParsesFixture() async throws {
        let trips = try await client(fixture: "trip").planTrip(originId: "51000001", destinationId: "51000300", at: Date())
        XCTAssertEqual(trips.count, 2)
        let t = trips[0]
        XCTAssertEqual(t.legs.count, 2)
        XCTAssertEqual(t.departure?.name, "Aeschenplatz")
        XCTAssertEqual(t.departure?.dateTime?.label, "08:56")
        XCTAssertEqual(t.durationLabel, "8 Min.")
        XCTAssertEqual(t.legs[0].line, "10")
        XCTAssertTrue(t.legs[0].kind == .tram)
        XCTAssertTrue(t.legs[1].isWalk)
        XCTAssertEqual(t.legs[1].timeMinute, 7)
        XCTAssertEqual(t.changes, 0)
        XCTAssertTrue(t.legs[0].disruptions.isEmpty, "Timetable-Hints sind keine Störungen")
        XCTAssertEqual(t.legs[1].style.background, "#8E8E93")
    }

    func test_durationLabel() {
        func d(_ s: String) -> String? { try? JSONDecoder().decode(Trip.self, from: Data("{\"duration\":\"\(s)\",\"legs\":[]}".utf8)).durationLabel }
        XCTAssertEqual(d("00:55"), "55 Min.")
        XCTAssertEqual(d("01:05"), "1 Std. 5 Min.")
        XCTAssertEqual(d("02:00"), "2 Std.")
    }

    func test_singleLegObjectAndInfosVariants() throws {
        let json = """
        {"duration":"00:10","legs":{"leg":{"mode":{"type":"3","number":"36","destination":"X"},
         "points":[{"name":"A","usage":"departure","dateTime":{"date":"01.01.2027","time":"10:00:00","rtTime":"10:03"}},
                   {"name":"B","usage":"arrival","dateTime":{"date":"01.01.2027","time":"10:10"}}],
         "infos":{"info":{"infoText":{"subtitle":"Umleitung","content":"<p>Bus&nbsp;f&auml;hrt</p>"}}}}}}
        """
        let t = try JSONDecoder().decode(Trip.self, from: Data(json.utf8))
        XCTAssertEqual(t.legs.count, 1)
        XCTAssertTrue(t.legs[0].kind == .bus)
        XCTAssertEqual(t.legs[0].disruptions.first?.title, "Umleitung")
        XCTAssertEqual(t.legs[0].disruptions.first?.text, "Bus fährt")
        XCTAssertEqual(t.departure?.dateTime?.label, "10:00")
        XCTAssertEqual(t.departure?.dateTime?.delayMinutes, 3)
        XCTAssertTrue(t.hasDisruptions)
    }

    func test_planTripEmpty() async throws {
        let none = try await EFAClient(transport: { _ in Data("{\"trips\":null}".utf8) })
            .planTrip(originId: "1", destinationId: "2", at: Date())
        XCTAssertTrue(none.isEmpty)
    }
}

final class NextDeparturesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func nd(_ line: String, _ minutes: Double) -> NextDeparture {
        NextDeparture(line: line, direction: "X", date: now.addingTimeInterval(minutes * 60))
    }

    func test_slotsStartNowAndDropDeparted() {
        let list = [nd("10", 2), nd("8", 5), nd("10", 9)]
        let slots = NextDepartures.slots(list, now: now)
        XCTAssertEqual(slots.count, 4)
        XCTAssertEqual(slots[0].date, now)
        XCTAssertEqual(slots[0].departures.count, 3)
        XCTAssertEqual(slots[1].departures.first?.line, "10")   // ab Abfahrt der ersten: sie selbst noch ≥ date
        XCTAssertEqual(slots[3].departures.count, 1)
    }

    func test_reloadWithinBudgetBounds() {
        let soon = [DepartureSlot(date: now, departures: [])]
        XCTAssertEqual(NextDepartures.reloadDate(slots: soon, now: now), now.addingTimeInterval(300))
        let far = [DepartureSlot(date: now.addingTimeInterval(3600), departures: [])]
        XCTAssertEqual(NextDepartures.reloadDate(slots: far, now: now), now.addingTimeInterval(1200))
    }

    func test_minutesRoundDown() {
        XCTAssertEqual(nd("10", 3.9).minutes(at: now), 3)
    }

    func test_fetchAppliesOverrideFilterAndSkipsDeparted() async throws {
        let stop = Stop(stopId: "51000001", stopName: "Aeschenplatz")
        let all = try await NextDepartures.fetch(stop: stop, client: client(fixture: "dm"), now: .distantPast)
        XCTAssertFalse(all.isEmpty)
        let none = try await NextDepartures.fetch(stop: stop, line: "NOPE", client: client(fixture: "dm"), now: .distantPast)
        XCTAssertTrue(none.isEmpty)
        let past = try await NextDepartures.fetch(stop: stop, client: client(fixture: "dm"), now: .distantFuture)
        XCTAssertTrue(past.isEmpty)
    }
}

final class WatchSyncTests: XCTestCase {
    func test_contextRoundTrip() throws {
        var d = SettingsData()
        d.stops = [Stop(stopId: "51000001", stopName: "Aeschenplatz", filters: [StopFilter(line: "10", direction: "")])]
        d.homeStop = Stop(stopId: "51000300", stopName: "Basel SBB")
        d.refreshInterval = 60
        let ctx = try XCTUnwrap(WatchSyncCodec.encode(d))
        XCTAssertEqual(WatchSyncCodec.decode(ctx), d)
        XCTAssertNil(WatchSyncCodec.decode(["x": 1]))
    }
}

final class SharedTripQueryTests: XCTestCase {
    func testParsesShareLink() {
        let q = SharedTripQuery(url: URL(string: "https://ov.b65.ch/trip/detail?from=1&to=2&date=20261211&dep=20:00")!)
        XCTAssertEqual(q, SharedTripQuery(url: URL(string: "ch.b65.ov://trip/detail?from=1&to=2&date=20261211&dep=20:00")!))
        XCTAssertEqual(q?.from, "1"); XCTAssertEqual(q?.dep, "20:00")
    }
    func testRejectsOtherLinks() {
        XCTAssertNil(SharedTripQuery(url: URL(string: "https://ov.b65.ch/?import=abc")!))
        XCTAssertNil(SharedTripQuery(url: URL(string: "https://ov.b65.ch/trip/detail?from=1")!))
    }
}

final class PinAndRouteTests: XCTestCase {
    func testPinnedStopsComeFirst() {
        let a = Stop(stopId: "1", stopName: "A", lat: 47.0, lon: 8.0)
        let b = Stop(stopId: "2", stopName: "B", lat: 47.5, lon: 8.5, pinned: true)
        XCTAssertEqual(Geo.sorted([a, b], lat: 47.0, lon: 8.0).map(\.stopName), ["B", "A"])
        XCTAssertEqual(Geo.sorted([a, b], lat: nil, lon: nil).map(\.stopName), ["B", "A"])
    }

    func testOldSettingsJSONStillDecodes() throws {
        let data = try JSONDecoder().decode(SettingsData.self, from: Data(#"{"stops":[{"stopId":"1","stopName":"A"}]}"#.utf8))
        XCTAssertFalse(data.stops[0].pinned)
        XCTAssertTrue(data.savedRoutes.isEmpty)
    }

    @MainActor func testSaveRouteDeduplicates() {
        let store = SettingsStore(persistence: .init(suiteName: "test-routes-\(UUID().uuidString)"))
        let x = StopResult(id: "1", name: "X"), y = StopResult(id: "2", name: "Y")
        store.saveRoute(from: x, to: y); store.saveRoute(from: x, to: y)
        XCTAssertEqual(store.savedRoutes.count, 1)
        store.removeRoute(id: store.savedRoutes[0].id)
        XCTAssertTrue(store.savedRoutes.isEmpty)
    }
}

final class DisruptionMatchTests: XCTestCase {
    func testMatchesByStopOrLine() {
        let d = Disruption(id: "1", title: "t", description: "", cause: "", validFrom: nil, validTo: nil,
                           affectedLines: ["10"], affectedStops: ["Aeschenplatz"])
        XCTAssertTrue(d.affects(stopName: "Basel, Aeschenplatz", lines: []))
        XCTAssertTrue(d.affects(stopName: "Muttenz", lines: ["10"]))
        XCTAssertFalse(d.affects(stopName: "Muttenz", lines: ["8"]))
    }
}

final class CancelledTests: XCTestCase {
    func testCancelledStatusDecodes() throws {
        let d = try JSONDecoder().decode(Departure.self, from: Data(#"{"realtimeTripStatus":"TRIP_CANCELLED"}"#.utf8))
        XCTAssertTrue(d.cancelled)
        XCTAssertFalse(try JSONDecoder().decode(Departure.self, from: Data(#"{"realtimeTripStatus":"MONITORED"}"#.utf8)).cancelled)
    }
}
