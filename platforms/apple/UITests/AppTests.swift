import XCTest

/// The app as a finger finds it. Needs platforms/qt/tests/site.py running on this Mac.
final class AppTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-fresh"]
        app.launch()
    }
    private func picture(_ name: String) {
        Thread.sleep(forTimeInterval: 0.9)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
    private var orb: XCUIElement { app.descendants(matching: .any)["orb"].firstMatch }
    /// Types once the field has the keyboard, as a person would.
    private func type(_ text: String, into f: XCUIElement) {
        let ready = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: f)
        wait(for: [ready], timeout: 10)
        f.typeText(text)
    }
    private func go(_ address: String) {
        orb.tap()
        let f = app.textFields["address"]
        XCTAssertTrue(f.waitForExistence(timeout: 5))
        type(address + "\n", into: f)
    }
    private func pull(_ x: Double, _ y: Double) {
        let c = orb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: x, dy: y)), withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    func testAnEveningWithBrwsr() {
        XCTAssertTrue(orb.waitForExistence(timeout: 20))
        picture("1-first-wall")
        go("localhost:18080/")
        XCTAssertTrue(app.webViews.staticTexts["Harbour notes"].firstMatch.waitForExistence(timeout: 20))
        picture("2-page")
        go("localhost:18080/three")
        XCTAssertTrue(app.webViews.staticTexts["Kiln diary"].firstMatch.waitForExistence(timeout: 20))
        pull(-90, 0)
        XCTAssertTrue(app.webViews.staticTexts["Harbour notes"].firstMatch.waitForExistence(timeout: 10), "a pull to the left goes back")
        orb.tap()
        app.buttons["Menu"].tap()
        picture("3-menu")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'This site'")).firstMatch.tap()
        picture("4-site")
        app.buttons["Back"].firstMatch.tap()
        app.buttons["Settings"].firstMatch.tap()
        picture("5-settings")
        app.buttons["Back"].firstMatch.tap()
        app.buttons["All pages"].firstMatch.tap()
        for p in ["two", "three", "four", "five"] {
            go("localhost:18080/" + p)
            XCTAssertTrue(orb.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 2.2)
            pull(-90, 0)   // nothing behind it: back to the wall
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Close '")).firstMatch.waitForExistence(timeout: 5), "back from a first page goes to the wall")
        }
        picture("6-wall")
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Harbour notes'")).firstMatch
        let wide = tile.frame.width
        app.pinch(withScale: 0.5, velocity: -1)
        picture("7-wall-denser")
        XCTAssertLessThan(tile.frame.width, wide * 0.8, "a pinch puts more pages to a row")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Close '")).firstMatch.tap()
        orb.tap()
        type("moss", into: app.textFields["address"])
        picture("8-address")
    }
}
