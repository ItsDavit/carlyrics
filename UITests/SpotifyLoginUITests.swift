import XCTest

final class SpotifyLoginUITests: XCTestCase {
    func testConnectOpensLoginPage() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"] // media library prompt
        if allow.waitForExistence(timeout: 10) { allow.tap() }

        app.buttons["Spotify"].tap()
        app.swipeUp()
        let connect = app.buttons["4. Connect Spotify"]
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
        XCTAssertFalse(connect.isEnabled, "needs a Client ID first")
        let field = app.textFields["3. Paste Client ID"]
        field.tap()
        field.typeText("0123456789abcdef0123456789abcdef\n")
        snap("1-setup")
        XCTAssertTrue(connect.isEnabled)
        connect.tap()
        // A made-up ID gets Spotify's error page; what matters is that the login page opens.
        let opened = app.webViews.firstMatch.waitForExistence(timeout: 30)
        snap("2-login")
        XCTAssertTrue(opened, app.debugDescription)
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
