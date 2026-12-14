import XCTest

/// The Remote Config company page. `-portalURL` is a Debug-only override that switches the page on
/// without the Firebase console.
final class PortalUITests: GameFlowUITests {
    override var launchArguments: [String] {
        ["-settings.hasOnboarded", "NO", "-settings.sound", "NO", "-portalURL", "https://example.com"]
    }

    override func testFullFlow() {}   // covered by GameFlowUITests

    /// splash → page, which stays open: only an unrecoverable error leads on into the app.
    func testCompanyPageFollowsSplash() {
        XCTAssertTrue(app.buttons["Reload"].waitForExistence(timeout: 10), "company page should follow the splash")
        XCTAssertTrue(app.buttons["Back"].exists)
        XCTAssertTrue(app.buttons["Home"].exists)
        Thread.sleep(forTimeInterval: 2)   // let the page load for the screenshot
        XCTAssertTrue(app.buttons["Reload"].exists, "the page should stay open")
        XCTAssertFalse(button(containing: "Skip").exists, "the app shouldn't open over the page")
        snap("95_portal")
    }
}

/// A page that can't load at all (here, a host that never resolves) is unrecoverable: the app
/// carries on into onboarding instead of showing it.
final class PortalUnreachableUITests: GameFlowUITests {
    override var launchArguments: [String] {
        ["-settings.hasOnboarded", "NO", "-settings.sound", "NO", "-portalURL", "https://roovix-portal-test.invalid/"]
    }

    override func testFullFlow() {}   // covered by GameFlowUITests

    func testUnreachablePageContinuesIntoApp() {
        XCTAssertTrue(button(containing: "Skip").waitForExistence(timeout: 15),
                      "an unreachable page should close and continue into the app")
        XCTAssertFalse(app.buttons["Reload"].exists, "the company page should be closed")
        snap("96_portal_unreachable")
    }
}
