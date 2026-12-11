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
        let header = app.buttons["Basel SBB"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertEqual(header.value as? String, "Eingeklappt")
        header.tap()
        XCTAssertEqual(header.value as? String, "Ausgeklappt")
        let open = XCTAttachment(screenshot: app.screenshot()); open.name = "ausgeklappt"; open.lifetime = .keepAlways; add(open)
        header.tap()
        XCTAssertEqual(header.value as? String, "Eingeklappt")
    }
}
