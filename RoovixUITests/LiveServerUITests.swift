import XCTest

/// Smoke test against the REAL Firebase project (no emulator). It checks that the deployed
/// security rules let a player create a room and delete their own data.
/// Skipped unless RUN_LIVE_TESTS=1 is set for the test runner.
final class LiveServerUITests: GameFlowUITests {
    override var launchArguments: [String] {
        ["-settings.hasOnboarded", "YES", "-settings.sound", "NO", "-portalOff", "YES"]
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["RUN_LIVE_TESTS"] == "1", "talks to the live Firebase project")
    }

    override func testFullFlow() {}   // covered by GameFlowUITests

    func testHostRoomThenDeleteDataOnLiveServer() {
        XCTAssertTrue(app.staticTexts["Quick Match"].waitForExistence(timeout: 10))
        let online = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH[c] %@", "online now")).firstMatch
        XCTAssertTrue(online.waitForExistence(timeout: 20), "should sign in and connect")

        // Creating a room is a write the old locked rules refused.
        tap(button(containing: "Host a room"))
        tap(labeled("Create room"))
        let shared = app.staticTexts["Share this code"].waitForExistence(timeout: 15)
        snap("90_live_room")
        XCTAssertTrue(shared, "the live rules should allow creating a room")
        tap(labeled("Close"))   // cancelling removes the room again

        // Delete my data, end to end.
        XCTAssertTrue(app.staticTexts["Quick Match"].waitForExistence(timeout: 5))
        tap(labeled("Profile"))
        Thread.sleep(forTimeInterval: 1.0)
        app.swipeUp()
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.5)
        tap(button(containing: "Delete my data"))
        let confirm = app.alerts.buttons["Delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        // Deleting goes straight back to onboarding, like a first launch (no "deleted" alert).
        let backToOnboarding = button(containing: "Skip").waitForExistence(timeout: 20)
        snap("92_live_after_delete")
        XCTAssertFalse(app.alerts["Couldn't delete your data"].exists, "the live rules should allow deleting your own data")
        XCTAssertTrue(backToOnboarding, "deleting should return to onboarding")
    }
}
