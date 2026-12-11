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
