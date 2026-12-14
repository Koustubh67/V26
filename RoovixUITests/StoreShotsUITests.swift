import XCTest

/// App Store captures on the `-demoData` player. Runs only when SCREENSHOT_DIR is set:
///
///     TEST_RUNNER_SCREENSHOT_DIR="$PWD/docs/app-store/raw" xcodebuild test -project Roovix.xcodeproj \
///       -scheme Roovix -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
///       -only-testing:RoovixUITests/StoreShotsUITests
///
/// Use a 1206×2622 simulator (iPhone 16 Pro or iPhone 17). Captures are named without a number;
/// the framer (`scripts/make-store-screenshots.swift`) adds `01-`, `02-` in `captions.json` order.
final class StoreShotsUITests: XCTestCase {
    private var app: XCUIApplication!
    private var dir: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("SCREENSHOT_DIR not set")
        }
        dir = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        app = XCUIApplication()
        // The company page is switched off so the captures never depend on the console.
        app.launchArguments = ["-demoData", "-skipOnboarding", "-portalOff", "YES", "-settings.sound", "NO"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Quick Match"].waitForExistence(timeout: 20), "Play tab should open")
        sleep(3)  // let the online badge connect
    }

    // MARK: Helpers

    private func capture(_ name: String) {
        try? app.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// Coordinate tap: avoids XCUITest's flaky scroll-to-visible in SwiftUI scroll views.
    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 6), "missing \(element)", file: file, line: line)
        // Keep clear of the floating tab bar at the bottom of the main tabs.
        if element.frame.maxY > app.frame.maxY - 160 {
            app.swipeUp()
            sleep(1)
        }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func tab(_ title: String) {
        tap(button(title))
        sleep(2)
    }

    /// Answers the toss (calls Odd, chooses to bat) until the number pad shows.
    private func passToss(handOver: Bool = false) {
        let end = Date().addingTimeInterval(30)
        while Date() < end {
            if button("1").exists && button("1").isHittable && button("1").isEnabled { return }
            let ready = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "I'm ")).firstMatch
            if handOver, ready.exists, ready.isHittable { ready.tap(); continue }
            if button("Odd").exists && button("Odd").isHittable { button("Odd").tap(); continue }
            if button("Bat first").exists && button("Bat first").isHittable { button("Bat first").tap(); continue }
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTFail("the number pad never appeared")
    }

    // MARK: Shots

    func testTabs() {
        capture("play")
        tab("Matches")
        capture("matches")
        tab("Profile")
        capture("profile")
    }

    func testSoloMatch() {
        tap(button(containing: "Rookie, Pro or Legend"))
        XCTAssertTrue(button("Start match").waitForExistence(timeout: 5))
        sleep(1)
        tap(button(containing: "Learns your habits"))
        sleep(1)
        capture("solo")

        tap(button("Start match"))
        passToss()
        // Three deliveries, then catch the reveal of the next one ("Six!" unless Legend reads it).
        for number in [4, 6, 2] {
            tap(button("\(number)"))
            sleep(3)
        }
        tap(button("6"))
        Thread.sleep(forTimeInterval: 1.2)
        capture("match")
    }

    func testPassAndPlay() {
        tap(button(containing: "Two players take turns"))
        XCTAssertTrue(button("Start match").waitForExistence(timeout: 5))
        for (field, name) in [("Player 1", "Sam"), ("Player 2", "Priya")] {
            let input = app.textFields.matching(NSPredicate(format: "value ==[c] %@", field)).firstMatch
            tap(input)
            input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + name)
        }
        tap(button("Start match"))
        passToss(handOver: true)
        tap(button("3"))
        XCTAssertTrue(app.staticTexts["No peeking!"].waitForExistence(timeout: 5))
        sleep(1)
        capture("pass-play")
    }
}
