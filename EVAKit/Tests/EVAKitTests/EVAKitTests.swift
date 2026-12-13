import Foundation
import XCTest
@testable import EVAKit

func fixture(_ name: String) throws -> Data {
    let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

func assertThrows(_ expected: EFAError, _ body: () async throws -> some Any, file: StaticString = #filePath, line: UInt = #line) async {
    do { _ = try await body(); XCTFail("kein Fehler", file: file, line: line) }
    catch { XCTAssertEqual(error as? EFAError, expected, file: file, line: line) }
}

func client(_ json: String) -> EFAClient { EFAClient { _ in Data(json.utf8) } }
func client(fixture name: String) -> EFAClient {
    EFAClient { _ in try fixture(name) }
}

final class ParsingTests: XCTestCase {
    func test_searchMultiple_filtersSwissStopsAndParsesLonLat() async throws {
        let res = try await client(fixture: "sf_multi").searchStops("Aeschen")
        // Wie in der PWA: grobe CH-Box, Aeschach (Lindau, lon 9.68) liegt noch innen
        XCTAssertTrue(res.contains { $0.name == "Aeschach, Bahnhof" })
        let a = try XCTUnwrap(res.first { $0.id == "51000001" })
        XCTAssertTrue(a.name == "Basel, Aeschenplatz")
        XCTAssertTrue(a.place == "Basel")
        XCTAssertTrue(abs(a.lat! - 47.55139) < 1e-6)   // lat ≠ lon: "lon,lat"
        XCTAssertTrue(abs(a.lon! - 7.595148) < 1e-6)
    }

    func test_searchDropsNonStopsAndPointsOutsideSwissBox() async throws {
        let json = #"""
        {"stopFinder":{"points":[
          {"anyType":"stop","name":"Berlin Hbf","stateless":"1","ref":{"id":"1","coords":"13.369,52.525"}},
          {"anyType":"street","name":"Strasse","ref":{"id":"2","coords":"7.59,47.55"}},
          {"anyType":"stop","name":"Ohne Koordinaten","ref":{"id":"3"}},
          {"anyType":"stop","name":"Zürich HB","stateless":"4","mainLoc":"Zürich","coords":"8.54,47.378"}]}}
        """#
        let res = try await client(json).searchStops("xx")
        XCTAssertEqual(res.map(\.name), ["Zürich HB"])
        XCTAssertEqual(res[0].id, "4")   // ref.id leer → stateless
    }

    func test_searchSingleResultObjectInsteadOfArray() async throws {
        let res = try await client(fixture: "sf_single").searchStops("Basel, Aeschenplatz")
        XCTAssertTrue(res.count == 1)
        XCTAssertTrue(res[0].id == "51000001")
    }

    func test_searchShortQueryReturnsEmptyWithoutRequest() async throws {
        let c = EFAClient { _ in XCTFail("kein Request erwartet"); return Data() }
        let r = try await c.searchStops(" a ")
        XCTAssertTrue(r.isEmpty)
    }

    func test_searchNullPointsIsEmpty() async throws {
        let r = try await client(#"{"stopFinder":{"points":null}}"#).searchStops("xx")
        XCTAssertTrue(r.isEmpty)
    }

    func test_departures_realResponse() async throws {
        let deps = try await client(fixture: "dm").getDepartures(stopId: "51000001")
        XCTAssertTrue(deps.count == 4)
        let d = deps[0]
        XCTAssertTrue(d.countdown == -2)               // String "-2" → Int
        XCTAssertTrue(d.servingLine?.displayNumber == "8")
        XCTAssertTrue(d.servingLine?.motType == 4)
        XCTAssertTrue(d.servingLine?.direction == "Weil am Rhein Bahnhof/Zentrum")
        XCTAssertTrue(d.dateTime?.hour == 15)
        XCTAssertTrue(d.realDateTime?.minute == 0)
        XCTAssertTrue(d.platformName == "A")
    }

    func test_departures_singleObjectAndNumbersAsNumbers() async throws {
        let json = #"""
        {"departureList":{"countdown":3,"stopID":51000001,
         "servingLine":{"number":10,"motType":4,"direction":"Dornach"},
         "dateTime":{"year":2026,"month":12,"day":11,"hour":9,"minute":5}}}
        """#
        let deps = try await client(json).getDepartures(stopId: "1")
        XCTAssertTrue(deps.count == 1)
        XCTAssertTrue(deps[0].countdown == 3)
        XCTAssertTrue(deps[0].servingLine?.number == "10")
        XCTAssertTrue(deps[0].stopID == "51000001")
    }

    func test_departures_missingListIsEmpty() async throws {
        let r = try await client("{}").getDepartures(stopId: "1")
        XCTAssertTrue(r.isEmpty)
    }

    func test_availableLines_sortedNumericAndDeduped() {
        func dep(_ n: String, _ d: String) -> Departure {
            Departure(servingLine: ServingLine(number: n, direction: d))
        }
        let l = EFAClient.availableLines(from: [dep("10", "B"), dep("2", "X"), dep("10", "A"), dep("10", "B"), dep("S3", "Y")])
        XCTAssertTrue(l.map(\.id) == ["2||X", "10||A", "10||B", "S3||Y"])
    }

    func test_nearestStop_usesAttrNameAndCoords() async throws {
        let found = try await client(fixture: "coord").findNearestStop(lat: 47.5474, lon: 7.5895)
        let s = try XCTUnwrap(found)
        XCTAssertTrue(s.id == "51000300")
        XCTAssertTrue(s.name == "Basel SBB")
        XCTAssertTrue(abs(s.lat! - 47.547394) < 1e-6)
        XCTAssertTrue(abs(s.lon! - 7.589354) < 1e-6)
    }

    func test_nearestStop_singlePinObject_andNone() async throws {
        let one = #"{"pins":{"type":"STOP","desc":"Bahnhof","locality":"Lörrach","stateless":"7000","coords":"7.66,47.61"}}"#
        let found = try await client(one).findNearestStop(lat: 47.6, lon: 7.6)
        let s = try XCTUnwrap(found)
        XCTAssertTrue(s.name == "Lörrach, Bahnhof")
        let none = try await client(#"{"pins":null}"#).findNearestStop(lat: 47, lon: 7)
        XCTAssertNil(none)
    }

    func test_resolveCoords() async {
        let ok = #"{"dm":{"points":{"point":{"ref":{"coords":"7.595148,47.551390"}}}}}"#
        let c = await client(ok).resolveStopCoords(stopId: "1")
        XCTAssertTrue(c?.lat == 47.55139 && c?.lon == 7.595148)
        let none = await client("{}").resolveStopCoords(stopId: "1")
        XCTAssertNil(none)
    }

    func test_urlEncodingMatchesURLSearchParams() {
        let u = EFAClient.url("XML_COORD_REQUEST", [("coord", "7.5:47.5:WGS84"), ("coordOutputFormat", "WGS84[DD.DDDDD]"), ("q", "Basel SBB")])
        XCTAssertTrue(u.absoluteString == "https://www.efa-bw.de/bvb3/XML_COORD_REQUEST?coord=7.5%3A47.5%3AWGS84&coordOutputFormat=WGS84%5BDD.DDDDD%5D&q=Basel%20SBB")
    }

    func test_errorsAreMapped() async {
        func fail(_ e: Error) -> EFAClient { EFAClient { _ in throw e } }
        await assertThrows(EFAError.offline) { try await fail(URLError(.notConnectedToInternet)).getDepartures(stopId: "1") }
        await assertThrows(EFAError.timeout) { try await fail(URLError(.timedOut)).getDepartures(stopId: "1") }
        await assertThrows(EFAError.http(503)) { try await fail(EFAError.http(503)).getDepartures(stopId: "1") }
        await assertThrows(EFAError.decoding) { try await client("nicht json").getDepartures(stopId: "1") }
    }
}

final class CountdownTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func test_countdownIsReducedByElapsedWholeMinutes() {
        let d = Departure(countdown: 5)
        XCTAssertTrue(Countdown.minutes(d, fetchedAt: t0, now: t0.addingTimeInterval(59)) == 5)
        XCTAssertTrue(Countdown.minutes(d, fetchedAt: t0, now: t0.addingTimeInterval(61)) == 4)
        XCTAssertTrue(Countdown.minutes(d, fetchedAt: t0, now: t0.addingTimeInterval(400)) == -1)
        XCTAssertTrue(Countdown.minutes(d, fetchedAt: nil, now: t0) == 5)
    }

    func test_countdownFallsBackToDepartureTime() throws {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = EFA.timeZone
        let dep = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 9, minute: 10))!
        let d = Departure(dateTime: EFADateTime(year: 2026, month: 12, day: 11, hour: 9, minute: 10))
        XCTAssertTrue(Countdown.minutes(d, fetchedAt: nil, now: dep.addingTimeInterval(-7 * 60 - 30)) == 7)
        XCTAssertTrue(Countdown.minutes(Departure(), fetchedAt: nil, now: t0) == nil)
    }

    func test_urgencyThresholdsAndLabels() {
        XCTAssertTrue(Countdown.urgency(nil) == .unknown)
        XCTAssertTrue(Countdown.urgency(-3) == .imminent)
        XCTAssertTrue(Countdown.urgency(1) == .imminent)
        XCTAssertTrue(Countdown.urgency(2) == .soon)
        XCTAssertTrue(Countdown.urgency(4) == .soon)
        XCTAssertTrue(Countdown.urgency(5) == .normal)
        XCTAssertTrue([nil, 0, -1, 1, 7].map { Countdown.label($0) } == ["—", "Jetzt", "Jetzt", "1 min", "7 min"])
        XCTAssertTrue(Countdown.label(60) == "60 min")
        let dep = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(Countdown.label(61, departure: dep) == dep.formatted(date: .omitted, time: .shortened))
    }

    func test_sortedPutsUnknownLast() {
        let ds = [Departure(countdown: 9), Departure(), Departure(countdown: 2)]
        XCTAssertTrue(Countdown.sorted(ds, fetchedAt: nil).map(\.countdown) == [2, 9, nil])
    }

    func test_filterSubstringCaseInsensitiveAndEmptyMatchesAll() {
        let a = Departure(servingLine: ServingLine(number: "10", direction: "Dornach Bahnhof"))
        let b = Departure(servingLine: ServingLine(number: "S3", direction: "Olten"))
        let ds = [a, b]
        XCTAssertTrue(Countdown.filter(ds, with: []).count == 2)
        XCTAssertTrue(Countdown.filter(ds, with: [StopFilter(line: "10", direction: "")]) == [a])
        XCTAssertTrue(Countdown.filter(ds, with: [StopFilter(line: "", direction: " OLTEN ")]) == [b])
        XCTAssertTrue(Countdown.filter(ds, with: [StopFilter(line: "10", direction: "olten")]).isEmpty)
        XCTAssertTrue(Countdown.filter(ds, with: [StopFilter(line: "s", direction: ""), StopFilter(line: "10", direction: "")]).count == 2)
    }
}

final class LineColorTests: XCTestCase {
    func test_priority() {
        XCTAssertTrue(LineStyle.style(number: "10", motType: 4) == .init(background: "#FFFF00", text: "#000000"))
        XCTAssertTrue(LineStyle.style(number: "S3", motType: 0).background == "#00963A")
        XCTAssertTrue(LineStyle.style(number: "u2", motType: 5).background == "#1C5FAD")
        XCTAssertTrue(LineStyle.style(number: "STR1", motType: 5).background == "#E5001A")
        XCTAssertTrue(LineStyle.style(number: "T4", motType: 5).background == "#E5001A")
        XCTAssertTrue(LineStyle.style(number: "Sonder", motType: 5) == .init(background: "#808080", text: "#000000"))
        XCTAssertTrue(LineStyle.style(number: "ICE", motType: 13).background == "#DB0A5B")
        XCTAssertTrue(LineStyle.style(number: "xx", motType: 99) == .fallback)
        XCTAssertTrue(LineStyle.style(for: nil) == .fallback)
        // number leer → symbol
        XCTAssertTrue(LineStyle.style(for: ServingLine(number: "", symbol: "11", motType: 4)).background == "#FF0000")
    }
}

@MainActor
final class SettingsTests: XCTestCase {
    func store(_ suite: String = UUID().uuidString) -> (SettingsStore, SettingsPersistence) {
        let p = SettingsPersistence(suiteName: suite)
        return (SettingsStore(persistence: p), p)
    }

    func test_addStopDedupesAndPersists() {
        let (s, p) = store()
        s.addStop(stopId: "1", stopName: "A")
        s.addStop(stopId: "1", stopName: "A2")
        s.addStop(stopId: "2", stopName: "B", lat: 47.5, lon: 7.6)
        XCTAssertTrue(s.stops.count == 2)
        let reloaded = p.load()
        XCTAssertTrue(reloaded.stops.map(\.stopName) == ["A", "B"])
        XCTAssertTrue(reloaded.stops[1].lat == 47.5)
    }

    func test_filtersUseInternalId_trimAndToggle() {
        let (s, _) = store()
        s.addStop(stopId: "1", stopName: "A")
        let id = s.stops[0].id
        s.addFilter(stopID: id, line: " 10 ", direction: " Dornach ")
        XCTAssertTrue(s.stops[0].filters.map(\.line) == ["10"])
        s.toggleFilter(stopID: id, line: "10", direction: "Dornach")
        XCTAssertTrue(s.stops[0].filters.isEmpty)
        s.toggleFilter(stopID: id, line: "S3", direction: "")
        XCTAssertTrue(s.stops[0].filters.count == 1)
        s.addFilter(stopID: "x", line: "1", direction: "")   // unbekannte id: ignoriert
        XCTAssertTrue(s.stops[0].filters.count == 1)
    }

    func test_stationHistoryMax3DedupeFront() {
        let (s, _) = store()
        for i in 1...4 { s.addToStationHistory(StopResult(id: "\(i)", name: "S\(i)")) }
        s.addToStationHistory(StopResult(id: "3", name: "S3"))
        XCTAssertTrue(s.stationHistory.map(\.id) == ["3", "4", "2"])
    }

    func test_homeStopRefreshAndMaxDeparturesPersist() {
        let (s, p) = store()
        s.setHomeStop(Stop(stopId: "9", stopName: "Home"))
        s.refreshInterval = 120
        s.maxDepartures = 99
        s.appearance = .dark
        let d = p.load()
        XCTAssertTrue(d.homeStop?.stopName == "Home")
        XCTAssertTrue(d.refreshInterval == 120)
        XCTAssertTrue(d.maxDepartures == 10)
        XCTAssertTrue(d.appearance == .dark)
        s.setHomeStop(nil)
        XCTAssertTrue(p.load().homeStop == nil)
    }

    func test_onChangeFiresButNotOnApply() {
        let (s, _) = store()
        var calls = 0
        s.onChange = { _ in calls += 1 }
        s.addStop(stopId: "1", stopName: "A")
        XCTAssertTrue(calls == 1)
        var d = SettingsData(); d.refreshInterval = 15
        s.apply(d)
        XCTAssertTrue(calls == 1 && s.refreshInterval == 15)
    }

    func test_decodesPartialJSONWithDefaults() throws {
        let d = try JSONDecoder().decode(SettingsData.self, from: Data(#"{"stops":[{"stopId":"1","stopName":"A"}],"maxDepartures":42}"#.utf8))
        XCTAssertTrue(d.stops[0].filters.isEmpty && d.refreshInterval == 30 && d.maxDepartures == 5)
    }

    // MARK: PWA-kompatibler Export/Import

    /// Vom PWA-Code erzeugt: btoa(unescape(encodeURIComponent(JSON.stringify(compact))))
    static let pwaCode = "W3siaSI6IjUxMDAwMDAxIiwibiI6IkJhc2VsLCBBZXNjaGVucGxhdHoiLCJsYSI6NDcuNTUxMzksImxvIjo3LjU5NTE0OCwiZiI6W1siMTAiLCJEb3JuYWNoIl0sWyIiLCJPbHRlbiJdXX0seyJpIjoiOTkiLCJuIjoiWsO8cmljaCJ9XQ=="

    func test_importsCodeProducedByPWA() throws {
        for input in [Self.pwaCode, "https://ov.b65.ch/?import=\(Self.pwaCode)", "ch.b65.ov://?import=\(Self.pwaCode)&x=1"] {
            let stops = try ConfigCode.decode(input)
            XCTAssertTrue(stops.map(\.stopId) == ["51000001", "99"])
            XCTAssertTrue(stops[0].stopName == "Basel, Aeschenplatz")
            XCTAssertTrue(stops[0].lat == 47.55139 && stops[0].lon == 7.595148)
            XCTAssertTrue(stops[0].filters.map { [$0.line, $0.direction] } == [["10", "Dornach"], ["", "Olten"]])
            XCTAssertTrue(stops[1].stopName == "Zürich" && stops[1].lat == nil && stops[1].filters.isEmpty)
        }
    }

    func test_exportIsByteCompatibleCompactJSON() throws {
        let stops = [Stop(stopId: "99", stopName: "Zürich"),
                     Stop(stopId: "1", stopName: "A/B", lat: 47.5, lon: 7.25, filters: [StopFilter(line: "10", direction: "X")])]
        let raw = try XCTUnwrap(Data(base64Encoded: ConfigCode.encode(stops)))
        XCTAssertTrue(String(decoding: raw, as: UTF8.self) == #"[{"i":"99","n":"Zürich"},{"f":[["10","X"]],"i":"1","la":47.5,"lo":7.25,"n":"A/B"}]"#)
        XCTAssertTrue(ConfigCode.exportURL(stops).hasPrefix("https://ov.b65.ch/?import="))
    }

    func test_roundTrip() throws {
        let stops = [Stop(stopId: "1", stopName: "Ä ö ü – ß", lat: 47.551390, lon: 7.595148,
                          filters: [StopFilter(line: "S3", direction: "")])]
        let back = try ConfigCode.decode(ConfigCode.exportURL(stops))
        XCTAssertTrue(back.count == 1 && back[0].stopName == "Ä ö ü – ß" && back[0].filters.first?.line == "S3")
        XCTAssertTrue(back[0].lat == 47.55139)
    }

    func test_plusSignsSurviveSpaceMangling() throws {
        let stops = [Stop(stopId: "1", stopName: "???>>>")]   // erzeugt "+" / "/" im Base64
        let code = ConfigCode.encode(stops)
        XCTAssertTrue(code.contains("+") || code.contains("/"))
        XCTAssertTrue(try ConfigCode.decode(code.replacingOccurrences(of: "+", with: " ")).first?.stopName == "???>>>")
    }

    func test_invalidCodesThrow() {
        for bad in ["", "%%%", "bm90IGpzb24=", "e30="] {   // leer, Müll, kein JSON, Objekt statt Array
            XCTAssertThrowsError(try ConfigCode.decode(bad)) { XCTAssertEqual($0 as? ConfigCode.DecodeError, .invalid) }
        }
    }
}
