import XCTest

/// Online end-to-end tests. They point the app at the LOCAL Realtime Database emulator
/// (`-rtdbEmulatorHost`) and expect `tools/online_bot.py` to be running as the opponent.
/// They are skipped unless RUN_ONLINE_TESTS=1 is set for the test runner.
final class OnlineFlowUITests: GameFlowUITests {
    override var launchArguments: [String] {
        ["-settings.hasOnboarded", "YES", "-settings.sound", "NO", "-portalOff", "YES", "-rtdbEmulatorHost", "127.0.0.1"]
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["RUN_ONLINE_TESTS"] == "1", "online tests need the emulator + bot")
    }

    override func testFullFlow() {}   // covered by GameFlowUITests

    private func waitUntilOnline() {
        XCTAssertTrue(app.staticTexts["Quick Match"].waitForExistence(timeout: 10))
        let online = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH[c] %@", "online now")).firstMatch
        XCTAssertTrue(online.waitForExistence(timeout: 20), "should sign in and connect")
    }

    func testQuickMatchAgainstBot() {
        waitUntilOnline()
        tap(labeled("Find a match"))
        Thread.sleep(forTimeInterval: 1.0)
        snap("70_quick_searching")
        playMatch(prefix: "71_quick", maxSeconds: 180)
    }

    /// Run WITHOUT the bot: nobody else is searching, so a stand-in player takes the match
    /// within seconds, and emoji reactions work.
    func testQuickMatchFallsBackToStandIn() {
        waitUntilOnline()
        tap(labeled("Find a match"))
        Thread.sleep(forTimeInterval: 1.0)
        snap("75_standin_searching")
        let reactions = labeled("Reactions")
        XCTAssertTrue(reactions.waitForExistence(timeout: 25), "a stand-in should take the match")
        let ready = Date().addingTimeInterval(10)
        while !reactions.isEnabled && Date() < ready { Thread.sleep(forTimeInterval: 0.3) }
        snap("76_standin_toss")
        reactions.tap()
        Thread.sleep(forTimeInterval: 0.5)
        snap("77_standin_tray")
        tap(labeled("Send On fire"))
        let bubble = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "You: On fire")).firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 2), "your emoji floats up")
        Thread.sleep(forTimeInterval: 0.4)
        snap("78_standin_reaction")
        playMatch(prefix: "79_standin", maxSeconds: 180)
        XCTAssertTrue(button(containing: "Find another match").exists, "plays like a Quick Match to the end")
    }

    func testJoinFriendsRoomHostedByBot() {
        waitUntilOnline()
        tap(button(containing: "Join with code"))
        Thread.sleep(forTimeInterval: 0.8)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(ProcessInfo.processInfo.environment["ROOM_CODE"] ?? "654321")
        snap("80_friends_code")
        tap(app.buttons["Join room"])
        playMatch(prefix: "81_friends", maxSeconds: 180)
    }
}
