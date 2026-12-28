import XCTest

final class BackgroundUITests: XCTestCase {
    /// The widget only updates by itself if iOS keeps the app awake after you leave it.
    func testKeepsRunningAfterLeavingApp() {
        let app = XCUIApplication()
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"] // media library prompt
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        XCTAssertEqual(stateAfterLeaving(app), .runningBackground)

        // Control: with the switch off iOS should put the app to sleep, or the check above proves nothing.
        app.activate()
        app.switches["Update lyrics automatically"].switches.firstMatch.tap()
        let off = stateAfterLeaving(app)
        app.activate()
        app.switches["Update lyrics automatically"].switches.firstMatch.tap() // leave it on for the other tests
        XCTAssertEqual(off, .runningBackgroundSuspended)
    }

    private func stateAfterLeaving(_ app: XCUIApplication) -> XCUIApplication.State {
        XCUIDevice.shared.press(.home)
        // Not Thread.sleep: that blocks the state updates and `state` stays at foreground.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "time passes")], timeout: 45)
        return app.state
    }
}
