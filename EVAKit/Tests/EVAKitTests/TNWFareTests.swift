import XCTest
@testable import EVAKit

final class TNWFareTests: XCTestCase {
    private func trip(_ names: [String]) throws -> Trip {
        func pt(_ n: String) -> String { #"{"name":"\#(n)"}"# }
        let seq = names.map(pt).joined(separator: ",")
        let json = #"{"legs":[{"mode":{"type":5,"number":"10"},"points":[\#(pt(names.first!)),\#(pt(names.last!))],"stopSeq":[\#(seq)]}]}"#
        return try JSONDecoder().decode(Trip.self, from: Data(json.utf8))
    }

    func test_zonesAndPrice() throws {
        XCTAssertEqual(TNWFare.zone("Allschwil, Zum Sporn"), "10")
        XCTAssertEqual(TNWFare.zone("Basel SBB"), "10")
        let one = try XCTUnwrap(TNWFare.estimate(trip(["Allschwil, Zum Sporn", "Basel Bachgraben", "Claraplatz", "Ciba"])))
        XCTAssertEqual(one.zones, 1); XCTAssertEqual(one.adult, 4.50)
        XCTAssertNil(TNWFare.estimate(try trip(["Basel SBB", "Nirgendwo, Unbekannt"])))
    }

    func test_personalPrice() throws {
        let e = try XCTUnwrap(TNWFare.estimate(trip(["Allschwil, Zum Sporn", "Basel Bachgraben", "Claraplatz", "Ciba"])))
        var p = FareProfile()
        XCTAssertEqual(TNWFare.personal(e, p).price, 4.50)
        p.hasHalbtax = true; XCTAssertEqual(TNWFare.personal(e, p).price, 3.10)
        p.hasHalbtax = false; p.age = .child; XCTAssertEqual(TNWFare.personal(e, p).price, 3.10)
        p.hasUAbo = true; XCTAssertEqual(TNWFare.personal(e, p).price, 0)
        p = FareProfile(); p.withChild = true; p.withDog = true
        XCTAssertEqual(TNWFare.personal(e, p).price, 4.50 + 3.10 + 3.10, accuracy: 0.001)
        p.hasJuniorCard = true
        XCTAssertEqual(TNWFare.personal(e, p).price, 4.50 + 3.10, accuracy: 0.001)
    }

    func test_oldProfileStillDecodes() throws {
        let json = #"{"stops":[],"fareProfile":{"age":"youth","hasGA":true}}"#
        let d = try JSONDecoder().decode(SettingsData.self, from: Data(json.utf8))
        XCTAssertEqual(d.fareProfile.age, .youth); XCTAssertTrue(d.fareProfile.hasGA); XCTAssertFalse(d.fareProfile.hasJuniorCard)
    }
}
