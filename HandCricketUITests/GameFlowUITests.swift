import XCTest

/// End-to-end smoke tests that drive real matches and save screenshots for review.
/// Screenshots go to $SCREENSHOT_DIR (default /tmp/handcricket-uitest).
class GameFlowUITests: XCTestCase {
    var app: XCUIApplication!
    let shotDir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? "/tmp/handcricket-uitest"

    /// Arguments for this test class's app launch.
    /// `-portalOff YES` keeps the Remote Config company page out of the way (Debug builds only).
    var launchArguments: [String] { ["-settings.hasOnboarded", "NO", "-settings.sound", "NO", "-portalOff", "YES"] }

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += launchArguments
        app.launch()
    }

    func snap(_ name: String) {
        try? FileManager.default.createDirectory(atPath: shotDir, withIntermediateDirectories: true)
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: URL(fileURLWithPath: "\(shotDir)/\(name).png"))
    }

    func labeled(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
    }

    func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// Coordinate tap — avoids XCUITest's flaky "scroll to visible" on SwiftUI ScrollViews.
    func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "missing \(element)", file: file, line: line)
        // Keep clear of the floating tab bar at the bottom of the main tabs.
        if element.frame.maxY > app.frame.maxY - 130 { app.swipeUp(); Thread.sleep(forTimeInterval: 0.5) }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func passOnboarding() {
        let skip = button(containing: "Skip")
        let found = skip.waitForExistence(timeout: 10)
        if !found {
            snap("00_debug")
            try? app.debugDescription.write(toFile: "\(shotDir)/00_debug.txt", atomically: true, encoding: .utf8)
        }
        XCTAssertTrue(found, "onboarding should appear after splash")
        snap("01_onboarding_1")
        labeled("Next").tap()
        Thread.sleep(forTimeInterval: 0.8)
        snap("02_onboarding_2")
        labeled("Next").tap()
        Thread.sleep(forTimeInterval: 0.8)
        snap("03_onboarding_3")
        labeled("Let's Play").tap()
        XCTAssertTrue(app.staticTexts["Quick Match"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2.5) // give Firebase a moment to report status
        snap("04_home")
    }

    /// Plays until the result screen, tapping random numbers. Returns number of deliveries played.
    @discardableResult
    func playMatch(prefix: String, maxSeconds: TimeInterval = 240) -> Int {
        let end = Date().addingTimeInterval(maxSeconds)
        var deliveries = 0
        var usedPower = false
        var shots = 0
        var idle = 0
        while Date() < end {
            if labeled("Back to Home").exists { break }

            let ready = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "I'm ")).firstMatch
            if ready.exists && ready.isHittable {
                if shots < 2 { snap("\(prefix)_shield"); shots += 1 }
                ready.tap()
                continue
            }
            for choice in ["Bat first", "Bowl first"] where labeled(choice).exists && labeled(choice).isHittable {
                snap("\(prefix)_toss_decide")
                labeled(choice).tap()
            }
            if labeled("Odd").exists && labeled("Odd").isHittable {
                snap("\(prefix)_toss_call")
                labeled("Odd").tap()
                continue
            }

            let key = labeled("\(Int.random(in: 1...6))")
            if key.exists && key.isEnabled && key.isHittable {
                if !usedPower, deliveries >= 1 {
                    let power = button(containing: "Power Shot (1)").exists ? button(containing: "Power Shot (1)") : button(containing: "Yorker Trap (1)")
                    if power.exists && power.isEnabled {
                        power.tap()
                        usedPower = true
                        snap("\(prefix)_power_armed")
                    }
                }
                if deliveries == 0 { snap("\(prefix)_first_pick") }
                key.tap()
                deliveries += 1
                Thread.sleep(forTimeInterval: 0.35)
                if deliveries <= 3 || deliveries % 4 == 0 {
                    // Wait for the reveal banner for a nice screenshot.
                    Thread.sleep(forTimeInterval: deliveries == 1 ? 1.6 : 0.9)
                    snap("\(prefix)_ball_\(deliveries)")
                }
            } else {
                idle += 1
                if idle == 30 {
                    snap("\(prefix)_stalled")
                    try? app.debugDescription.write(toFile: "\(shotDir)/\(prefix)_stalled.txt", atomically: true, encoding: .utf8)
                }
                Thread.sleep(forTimeInterval: 0.25)
                continue
            }
            idle = 0
        }
        XCTAssertTrue(labeled("Back to Home").waitForExistence(timeout: 10), "match should reach the result screen")
        Thread.sleep(forTimeInterval: 0.6)
        snap("\(prefix)_result")
        return deliveries
    }

    func testFullFlow() {
        passOnboarding()

        // How to play (ⓘ)
        tap(labeled("How to play"))
        XCTAssertTrue(app.staticTexts["Hand signs"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.2)
        snap("04b_how_to_play")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.6)
        snap("04c_how_to_play_more")
        tap(labeled("Close"))
        Thread.sleep(forTimeInterval: 0.8)

        // Solo (Legend, Super Over)
        tap(button(containing: "Rookie, Pro or Legend"))
        XCTAssertTrue(labeled("Start match").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        tap(button(containing: "Learns your habits"))
        Thread.sleep(forTimeInterval: 0.4)
        snap("05_solo_setup")
        tap(labeled("Start match"))
        let soloBalls = playMatch(prefix: "10_solo")
        XCTAssertGreaterThan(soloBalls, 0)
        tap(labeled("Back to Home"))

        // The Play tab should now show the match in its form guide and history.
        XCTAssertTrue(app.staticTexts["Quick Match"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        snap("20_play_after_match")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.5)
        snap("20b_play_after_match_bottom")
        app.swipeDown()

        // Pass & Play (Super Over)
        tap(button(containing: "Two players take turns"))
        XCTAssertTrue(labeled("Start match").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        snap("21_pnp_setup")
        tap(button(containing: "Super Over"))
        tap(labeled("Start match"))
        playMatch(prefix: "30_pnp")
        tap(labeled("Back to Home"))

        // Friends sheet: host, then switch to join
        XCTAssertTrue(app.staticTexts["Quick Match"].waitForExistence(timeout: 5))
        tap(button(containing: "Host a room"))
        Thread.sleep(forTimeInterval: 0.9)
        snap("40_friends_host")
        tap(button(containing: "Join a room"))
        Thread.sleep(forTimeInterval: 0.8)
        snap("41_friends_join")
        app.swipeDown(velocity: .fast)
        Thread.sleep(forTimeInterval: 0.8)

        // Matches tab, then filter to Solo
        tap(labeled("Matches"))
        Thread.sleep(forTimeInterval: 1.0)
        snap("50_matches")
        tap(button(containing: "Solo"))
        Thread.sleep(forTimeInterval: 0.6)
        snap("51_matches_solo")

        // Tap a match for its ball-by-ball scorecard
        tap(app.buttons["matchRow"].firstMatch)
        XCTAssertTrue(app.staticTexts["Scorecard"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1st innings"].exists || app.staticTexts["1ST INNINGS"].exists, "scorecard lists the innings")
        Thread.sleep(forTimeInterval: 0.8)
        snap("52_scorecard")
        tap(labeled("Close"))
        Thread.sleep(forTimeInterval: 0.6)

        // Profile tab and the edit sheet
        tap(labeled("Profile"))
        Thread.sleep(forTimeInterval: 1.0)
        snap("60_profile")
        tap(button(containing: "Edit name & avatar"))
        XCTAssertTrue(app.staticTexts["Choose your avatar"].waitForExistence(timeout: 5))
        // Pick an avatar that differs from the current one (state can persist between runs),
        // so the sheet has a change to save.
        tap(labeled("Fire avatar"))
        Thread.sleep(forTimeInterval: 0.4)
        if !labeled("Save changes").exists {
            XCTAssertTrue(labeled("No changes yet").exists, "Save stays disabled until something changes")
            tap(labeled("Star avatar"))
            Thread.sleep(forTimeInterval: 0.4)
        }
        snap("62_edit_profile")
        tap(labeled("Save changes"))
        Thread.sleep(forTimeInterval: 0.9)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.5)
        snap("61_profile_bottom")
    }
}
