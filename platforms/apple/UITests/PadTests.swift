import XCTest

/// The same app on an iPad: upright and on its side, with a keyboard and a pointer, and in a narrow window.
/// Needs platforms/qt/tests/site.py running on this Mac. On an iPhone it has nothing to say.
final class PadTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "for an iPad")
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-fresh"]
        app.launch()
        XCTAssertTrue(orb.waitForExistence(timeout: 60))
        wait(2)         // a key pressed sooner may be lost
        print("brwsr pad: window", window, "pointer", XCUIDevice.shared.supportsPointerInteraction)
    }
    private func picture(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
    private var orb: XCUIElement { app.descendants(matching: .any)["orb"].firstMatch }
    private var address: XCUIElement { app.textFields["address"].firstMatch }
    private var window: CGRect { app.windows.firstMatch.frame }
    private var tile: XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS ', '")).firstMatch }
    private func wait(_ s: Double) { Thread.sleep(forTimeInterval: s) }
    private func turn(_ way: UIDeviceOrientation) { XCUIDevice.shared.orientation = way; wait(1.5) }
    private func press(_ k: XCUIKeyboardKey, _ m: XCUIElement.KeyModifierFlags = []) { app.typeKey(k, modifierFlags: m); wait(0.7) }
    private func press(_ k: String, _ m: XCUIElement.KeyModifierFlags = []) { app.typeKey(k, modifierFlags: m); wait(0.7) }
    private func go(_ path: String, _ title: String) {
        // Just after a start the simulator loses keys, so it gets a second chance to hear this one.
        for i in 1...3 where !address.exists { press("l", .command); if !address.waitForExistence(timeout: 4) { print("brwsr pad: ⌘L not heard,", i) } }
        XCTAssertTrue(address.exists, "⌘L asks for an address")
        type("localhost:18080/" + path + "\n", into: address)
        XCTAssertTrue(app.webViews.staticTexts[title].firstMatch.waitForExistence(timeout: 90), title)
    }
    /// Types once the field has the keyboard, as a person would.
    private func type(_ text: String, into f: XCUIElement) {
        let ready = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: f)
        wait(for: [ready], timeout: 10)
        f.typeText(text)
    }
    /// Esc, or ⌘. which iPadOS counts as the same for keyboards without one: the simulator doesn't pass every Esc on.
    /// When neither is heard, the walk goes on by another way.
    private func esc(_ what: String, until done: () -> Bool, otherwise: () -> Void) {
        for (name, key) in [("Esc", { self.press(.escape) }), ("⌘.", { self.press(".", .command) })] where !done() {
            key()
            for _ in 0..<6 where !done() { wait(0.5) }
            print("brwsr pad:", what, name, done())
        }
        XCTAssertTrue(done(), what)
        if !done() { otherwise(); wait(1) }
    }
    private func outside() { app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.12)).tap() }
    private func beside() { app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5)).tap(); wait(1) }

    func testAWideScreen() {
        fill()
        picture("01-first-wall")
        XCTAssertLessThan(tile.frame.width, window.width / 3 + 1, "a wide wall has more than a phone's two to a row")
        turn(.landscapeLeft)
        picture("02-first-wall-side")
        let last = app.buttons.matching(NSPredicate(format: "label CONTAINS ', '")).allElementsBoundByIndex.map(\.frame.maxY).max() ?? 0
        XCTAssertGreaterThan(last, window.height * 0.9, "the first wall fills the screen")
        go("", "Harbour notes")
        picture("03-page-side")
        orb.tap()
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5))
        picture("04-address-side")
        // The keyboard has a Go of its own.
        let ends = app.buttons.matching(identifier: "Go").allElementsBoundByIndex.map(\.frame).filter { abs($0.height - 54) < 2 }.map(\.maxX)
        XCTAssertGreaterThan(ends.max() ?? 0, window.width - 110, "the bar opens where the orb was")
        app.buttons["Menu"].tap()
        picture("05-menu-side")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'This site'")).firstMatch.tap()
        picture("06-site-side")
        app.buttons["Back"].firstMatch.tap()
        app.buttons["Settings"].firstMatch.tap()
        picture("07-settings-side")
        turn(.portrait)
        picture("08-settings")
        esc("Esc closes the menu", until: { orb.exists }, otherwise: outside)
        picture("09-page")

        // Up on the orb: the share sheet, out of the orb. On a tablet kept in light.
        XCUIDevice.shared.appearance = .light
        let c = orb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: 0, dy: -100)), withVelocity: .slow, thenHoldForDuration: 0.1)
        let sheet = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'ActivityListView' OR label == 'Copy' OR label BEGINSWITH 'Add to'")).firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
        XCTAssertGreaterThan(sheet.frame.midX, window.width / 2, "the share sheet is by the orb")
        picture("10-share-light")
        beside()
        XCUIDevice.shared.appearance = .dark

        // A keyboard.
        go("two", "A field guide to moss")
        press("f", .command)
        type("report", into: app.textFields["find"])
        picture("11-find")
        esc("Esc ends find", until: { orb.exists }, otherwise: { app.buttons["Done"].tap() })
        press("x", [.command, .shift])
        app.webViews.staticTexts["A field guide to moss"].firstMatch.tap()
        picture("12-zap")
        esc("Esc ends zapping", until: { orb.exists }, otherwise: { app.buttons["Done"].tap() })
        press("[", .command)
        XCTAssertTrue(app.webViews.staticTexts["Harbour notes"].firstMatch.waitForExistence(timeout: 20), "⌘[ goes back")
        for (p, t) in [("three", "Kiln diary"), ("four", "Night trains"), ("five", "Sunday market")] {
            press("t", .command)
            go(p, t)
            wait(1.6)
        }
        press(.upArrow, .option)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Close '")).firstMatch.waitForExistence(timeout: 5), "⌥↑ is the wall")
        picture("13-wall")
        let was = tile.frame.width
        press("=", .command)
        picture("14-wall-bigger")
        XCTAssertGreaterThan(tile.frame.width, was * 1.2, "⌘+ puts fewer to a row")
        press("0", .command)
        XCTAssertEqual(tile.frame.width, was, accuracy: 1)
        turn(.landscapeLeft)
        if XCUIDevice.shared.supportsPointerInteraction { tile.hover() }
        picture("15-wall-side-pointer")

        // The address by keyboard: down is towards the bar, up is away from it.
        press("l", .command)
        type("no", into: address)
        wait(1)
        press(.upArrow)
        picture("16-found")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "selected == true")).firstMatch.exists, "the arrows choose")
        esc("Esc closes the address", until: { !address.exists }, otherwise: outside)
        press("l", .command)
        // Not a question of the page's own: a page in the middle of asking one stands still, and so would this.
        type("localhost:18080/file\n", into: address)
        let no = app.buttons["Don't save"].firstMatch
        XCTAssertTrue(no.waitForExistence(timeout: 20))
        picture("17-question")
        esc("Esc says no", until: { !no.exists }, otherwise: { no.tap() })
    }

    func testThenANarrowWindow() {
        go("", "Harbour notes")
        pull(to: CGSize(width: 390, height: 900))
        picture("22-narrow-page")
        XCTAssertLessThan(window.width, 600)
        orb.tap()
        app.buttons["Menu"].tap()
        picture("23-narrow-menu")
        app.buttons["All pages"].firstMatch.tap()
        picture("24-narrow-wall")
        XCTAssertLessThanOrEqual(tile.frame.width, window.width / 2 + 1)
        XCTAssertGreaterThan(tile.frame.width, window.width / 3, "a narrow wall is a phone's")
    }

    /// Takes the window by its lower right corner, as a finger does.
    private func pull(to size: CGSize) {
        let w = app.windows.firstMatch
        let start = w.coordinate(withNormalizedOffset: .zero)
        let corner = w.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -8, dy: -8))
        corner.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: size.width, dy: size.height)), withVelocity: .slow, thenHoldForDuration: 0.3)
        wait(2)
        print("brwsr pad: window now", window, "app", app.frame)
    }

    /// iPadOS may open an app in a window. Makes it fill the screen, one way or another.
    private func fill() {
        let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.width
        for way in ["double tap", "keys", "Settings"] where window.width < screen - 1 {
            switch way {
            case "double tap": app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 14)).doubleTap()
            case "keys": app.typeKey("f", modifierFlags: .function)
            default:
                let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
                settings.launch()
                let row = settings.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Multitasking'")).firstMatch
                if row.waitForExistence(timeout: 20) { row.tap() }
                let whole = settings.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Full Screen Apps'")).firstMatch
                if whole.waitForExistence(timeout: 10) { whole.tap() }
                picture("00-multitasking")
                app.activate()
            }
            Thread.sleep(forTimeInterval: 2)
            print("brwsr pad: after", way, window, "of", screen)
        }
        XCTAssertGreaterThanOrEqual(window.width, screen - 1, "the window fills the screen")
    }
}
