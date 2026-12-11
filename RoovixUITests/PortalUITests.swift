import XCTest

/// The Remote Config company page: splash → page → Continue → onboarding.
/// `-portalURL` is a Debug-only override that switches the page on without the Firebase console.
final class PortalUITests: GameFlowUITests {
    override var launchArguments: [String] {
        ["-settings.hasOnboarded", "NO", "-settings.sound", "NO", "-portalURL", "https://example.com"]
    }

    override func testFullFlow() {}   // covered by GameFlowUITests

    func testContinueLeavesCompanyPage() {
        let continueButton = app.buttons["portal.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10), "company page should follow the splash")
        XCTAssertTrue(app.buttons["Back"].exists)
        XCTAssertTrue(app.buttons["Reload"].exists)
        Thread.sleep(forTimeInterval: 2)   // let the page load for the screenshot
        snap("95_portal")

        continueButton.tap()
        XCTAssertTrue(button(containing: "Skip").waitForExistence(timeout: 5), "Continue should open onboarding")
        snap("96_portal_continue")
    }
}
