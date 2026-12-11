import XCTest

/// Rauchtest: App startet, alle drei Tabs sind erreichbar; Screenshots hängen am Testergebnis.
@MainActor
final class SmokeTests: XCTestCase {
    func testTabsAreReachable() {
        let app = XCUIApplication()
        app.launch()
        for (name, header) in [("Abfahrten", "Abfahrten"), ("Reiseplaner", "Reiseplaner"), ("Einstellungen", "Einstellungen")] {
            app.tabBars.buttons[name].tap()
            XCTAssertTrue(app.staticTexts[header].firstMatch.waitForExistence(timeout: 5), header)
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways
            add(shot)
        }
    }
}

/// Funktionstest: Haltestellenkarte klappt auf und wieder zu.
@MainActor
final class CardTests: XCTestCase {
    func testStopCardTogglesExpandedState() {
        let app = XCUIApplication()
        app.launchArguments += ["-seedStop", "8500010"]
        app.launch()
        let header = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Basel SBB'")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertEqual(header.value as? String, "Eingeklappt")
        header.tap()
        XCTAssertEqual(header.value as? String, "Ausgeklappt")
        let open = XCTAttachment(screenshot: app.screenshot()); open.name = "ausgeklappt"; open.lifetime = .keepAlways; add(open)
        header.tap()
        XCTAssertEqual(header.value as? String, "Eingeklappt")
    }
}

/// Nähe-Karte (braucht Standort + Netz): klappt auf und zu.
@MainActor
final class NearbyCardTests: XCTestCase {
    func testNearbyCardToggles() throws {
        let app = XCUIApplication()
        app.launch()
        let header = app.buttons.matching(NSPredicate(format: "label CONTAINS 'In deiner Nähe'")).firstMatch
        try XCTSkipUnless(header.waitForExistence(timeout: 15), "keine Nähe-Karte (Standort/Netz)")
        XCTAssertEqual(header.value as? String, "Eingeklappt")
        header.tap()
        XCTAssertEqual(header.value as? String, "Ausgeklappt")
        let s = XCTAttachment(screenshot: app.screenshot()); s.name = "nearby offen"; s.lifetime = .keepAlways; add(s)
        header.tap()
        XCTAssertEqual(header.value as? String, "Eingeklappt")
    }
}
