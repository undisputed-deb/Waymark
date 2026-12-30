import XCTest

/// Walks the main flow on sample data and writes screenshots to ios/screenshots/.
final class LegwiseUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testFlowLight() {
        walkThrough(appearance: .light, suffix: "light")
    }

    @MainActor func testFlowDark() {
        walkThrough(appearance: .dark, suffix: "dark")
    }

    @MainActor func testLargeText() {
        let app = launch(
            .light,
            extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        )
        app.buttons["shortcut-work"].tap()
        XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["tradeoff-sentence"].waitForExistence(timeout: 10))
        shoot("tradeoff-large-text")
        scroll(app, to: app.buttons["Ride"]).tap()
        scroll(app, to: app.buttons["route-mixed"].firstMatch)
        shoot("results-large-text")
    }

    @MainActor func testDoubleTapOpensResultsOnce() {
        let app = launch(.light)
        XCTAssertTrue(app.buttons["shortcut-work"].waitForExistence(timeout: 10))
        app.buttons["shortcut-work"].doubleTap()
        XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 10))
        app.navigationBars["Routes"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Plan"].waitForExistence(timeout: 5))
    }

    @MainActor func testDestinationSearchHasNoCurrentLocation() {
        let app = launch(.light)
        XCTAssertTrue(app.buttons["field-To"].waitForExistence(timeout: 10))
        app.buttons["field-To"].tap()
        XCTAssertTrue(app.navigationBars["Destination"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Current location"].exists)
    }

    @MainActor func testAskTab() {
        let app = launch(.light)
        app.tabBars.buttons["Ask"].tap()
        let field = app.descendants(matching: .any)["chat-field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("go to the office\n")
        XCTAssertTrue(app.buttons["chat-detail"].firstMatch.waitForExistence(timeout: 10))
        shoot("chat-english")
        field.tap()
        field.typeText("bangla bolo\n")
        let bengali = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'রাইডশেয়ার'")).firstMatch
        XCTAssertTrue(bengali.waitForExistence(timeout: 10))
        shoot("chat-bengali")
    }

    @MainActor private func walkThrough(appearance: XCUIDevice.Appearance, suffix: String) {
        let app = launch(appearance)
        XCTAssertTrue(app.buttons["shortcut-work"].waitForExistence(timeout: 10))
        shoot("plan-\(suffix)")

        app.buttons["field-To"].tap()
        XCTAssertTrue(app.navigationBars["Destination"].waitForExistence(timeout: 5))
        shoot("search-\(suffix)")
        app.buttons["Cancel"].firstMatch.tap()

        app.buttons["shortcut-work"].tap()
        XCTAssertTrue(app.staticTexts["tradeoff-sentence"].waitForExistence(timeout: 10))
        shoot("tradeoff-\(suffix)")
        XCTAssertTrue(app.buttons["Ride"].waitForExistence(timeout: 10))
        app.buttons["Ride"].tap()
        let mixed = scroll(app, to: app.buttons["route-mixed"].firstMatch)
        shoot("results-\(suffix)")

        mixed.tap()
        XCTAssertTrue(app.buttons["How we calculate CO2"].waitForExistence(timeout: 5))
        sleep(3) // map tiles
        shoot("detail-\(suffix)")

        app.buttons["How we calculate CO2"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["How we calculate CO2"].waitForExistence(timeout: 5))
        shoot("co2-\(suffix)")
        app.buttons["Done"].firstMatch.tap()

        app.swipeUp()
        shoot("detail-steps-\(suffix)")

        app.navigationBars.buttons.firstMatch.tap()
        // Back on results, possibly scrolled down.
        for _ in 0 ..< 3 where !app.buttons["Transit"].isHittable {
            app.swipeDown()
        }
        app.buttons["Transit"].tap()
        XCTAssertTrue(app.buttons["tradeoff-transit"].exists)
        scroll(app, to: app.buttons["route"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["Before you go"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["next-departure"].firstMatch.waitForExistence(timeout: 5))
        sleep(3) // map tiles
        shoot("missed-\(suffix)")
        app.swipeUp()
        shoot("checks-\(suffix)")

        scroll(app, to: app.buttons["I took this trip"]).tap()
        XCTAssertTrue(app.buttons["Undo last trip"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["11 paid rides until free rides"].exists)
        shoot("farecap-\(suffix)")
        app.buttons["Undo last trip"].tap()
        XCTAssertTrue(app.staticTexts["12 paid rides until free rides"].waitForExistence(timeout: 5))
    }

    /// Lists build rows lazily, so swipe until the element is on screen.
    @MainActor @discardableResult
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) -> XCUIElement {
        for _ in 0 ..< 6 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        return element
    }

    @MainActor private func launch(_ appearance: XCUIDevice.Appearance, extra: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.appearance = appearance
        let app = XCUIApplication()
        app.launchArguments = ["-sampleData"] + (appearance == .dark ? ["-darkMode"] : []) + extra
        app.launch()
        return app
    }

    @MainActor private func shoot(_ name: String) {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("screenshots")
        let png = XCUIScreen.main.screenshot().pngRepresentation
        XCTAssertNoThrow(try png.write(to: folder.appendingPathComponent("\(name).png")))
    }
}
