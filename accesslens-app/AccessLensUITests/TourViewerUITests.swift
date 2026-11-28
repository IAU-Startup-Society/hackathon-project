import XCTest

/// AccessView photo walkthrough on the labelled fixture tour (P04-T06/T07, 04 §5.8, §8).
/// `-ALOpenFixtureTour YES` (Debug only) presents the fixture tour full screen without going through place detail.
@MainActor
final class TourViewerUITests: XCTestCase {
    // Fixture IDs from Domain/ToursService.swift (FixtureTours).
    nonisolated static func fixtureID(_ suffix: String) -> String { "00000000-0000-7000-8000-000000\(suffix)" }
    nonisolated static let stops = ["0004a1", "0004a2", "0004a3"].map(fixtureID)
    nonisolated static let hotspotsByStop: [[String]] = [["0005b1", "0005b2"], ["0005b3", "0005b4"], ["0005b5", "0005b6"]].map { $0.map(fixtureID) }

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(contentSize: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-ALUseFixtureServices", "YES", "-ALOpenFixtureTour", "YES",
        ]
        if let contentSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize] }
        app.launch()
        return app
    }

    func testFixtureTourLinksHotspotsTextTourAndAudits() throws {
        let app = launch()
        let title = app.staticTexts["tourStopTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertEqual(title.label, "Stop 1 of 3 · Sample entrance")
        XCTAssertEqual(element(app, "tourKindLabel").label, "Photo walkthrough")
        XCTAssertTrue(element(app, "tourSampleLabel").exists, "drawn images carry the Sample image label")
        XCTAssertTrue(fixtureLabel(app).exists, "fixture tours carry the Demo fixture label")
        attach(app, "viewer-stop-1")
        try audit(app)
        settle() // let the app become interactive again after the audit

        // Stop 1: both hotspots, then forward.
        try openEveryHotspot(app, stop: 0)
        tapLink(app, "0007c1", label: "To the lobby →", expectTitle: "Stop 2 of 3 · Sample lobby")
        // Stop 2: observation + info hotspot, then forward.
        try openEveryHotspot(app, stop: 1)
        tapLink(app, "0007c3", label: "To the corridor →", expectTitle: "Stop 3 of 3 · Sample corridor")
        try openEveryHotspot(app, stop: 2)
        attach(app, "viewer-stop-3")
        // And back again: every link button is used once.
        tapLink(app, "0007c4", label: "Back to the lobby →", expectTitle: "Stop 2 of 3 · Sample lobby")
        tapLink(app, "0007c2", label: "Back to the entrance →", expectTitle: "Stop 1 of 3 · Sample entrance")

        // Text tour: every stop as a heading, then back to the photos.
        element(app, "tourTextToggle").tap()
        XCTAssertTrue(element(app, "textTour").waitForExistence(timeout: 5))
        for stop in Self.stops {
            XCTAssertTrue(element(app, "textTourStop-\(stop)").exists, "stop \(stop) missing from the text tour")
        }
        let stopHeading = element(app, "textTourStop-\(Self.stops[1])")
        XCTAssertTrue(stopHeading.label.contains("Sample lobby") && stopHeading.label.contains("Stop 2 of 3"), stopHeading.label)
        let exit = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "To the corridor → stop 3: Sample corridor")).firstMatch
        XCTAssertTrue(exit.exists, "exit line in the text tour")
        attach(app, "text-tour")
        try audit(app)

        element(app, "tourTextToggle").tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        element(app, "tourClose").tap()
        XCTAssertTrue(app.tabBars.firstMatch.buttons["Explore"].waitForExistence(timeout: 5))
    }

    /// Text tour at AX3 (Accessibility Extra Large): nothing is truncated and the last stop is reachable by scrolling.
    func testTextTourAtAX3() throws {
        let app = launch(contentSize: "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(element(app, "tourTextToggle").waitForExistence(timeout: 15))
        element(app, "tourTextToggle").tap()
        XCTAssertTrue(element(app, "textTour").waitForExistence(timeout: 5))
        attach(app, "text-tour-ax3-top")
        try audit(app)
        let last = element(app, "textTourStop-\(Self.stops[2])")
        var swipes = 0
        while !last.isHittable && swipes < 15 {
            element(app, "textTour").swipeUp()
            swipes += 1
        }
        XCTAssertTrue(last.isHittable, "last stop reachable by scrolling")
        settle(seconds: 3) // momentum scrolling at AX3 runs long; the contrast check samples pixels
        attach(app, "text-tour-ax3-last-stop")
        try audit(app)
    }

    /// 360° viewer on the labelled TEST PATTERN fixture (`-ALOpenFixturePanorama YES`): honest labels, look controls
    /// with a spoken heading, a spherical hotspot, and a spherical link that keeps the compass heading.
    func testPanoramaTestPatternViewer() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-ALUseFixtureServices", "YES", "-ALOpenFixturePanorama", "YES",
        ]
        app.launch()
        let title = app.staticTexts["tourStopTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertEqual(title.label, "Stop 1 of 2 · Test pattern A")
        XCTAssertEqual(element(app, "tourKindLabel").label, "360° tour")
        XCTAssertEqual(element(app, "tourPanoramaLabel").label, "360° still image · capture date unknown")
        XCTAssertTrue(element(app, "tourTestPatternLabel").exists, "drawn panoramas carry the Test pattern label")
        XCTAssertTrue(fixtureLabel(app).exists)

        let stage = element(app, "panoramaStage")
        XCTAssertTrue(stage.waitForExistence(timeout: 10))
        XCTAssertEqual(stage.label, "Test pattern: a drawn grid for checking the 360° viewer, not a photo of a real place")
        expectHeading(stage, "Facing the start view")
        for control in ["panoramaLookLeft", "panoramaLookRight", "panoramaLookUp", "panoramaLookDown", "panoramaRecenter"] {
            let button = element(app, control)
            XCTAssertTrue(button.exists, control)
            XCTAssertGreaterThanOrEqual(button.frame.width, 43.99)
            XCTAssertGreaterThanOrEqual(button.frame.height, 43.99)
        }
        XCTAssertEqual(element(app, "panoramaLookRight").label, "Look right")
        let hotspot = element(app, "tourHotspot-\(Self.fixtureID("0008b1"))")
        XCTAssertTrue(hotspot.waitForExistence(timeout: 10), "spherical hotspot projected into view")
        settle(seconds: 2) // texture upload
        attach(app, "panorama-start")
        try audit(app)
        settle()

        element(app, "panoramaLookRight").tap()
        expectHeading(stage, "Facing 30° right of the start view")
        element(app, "panoramaLookUp").tap()
        expectHeading(stage, "Facing 30° right of the start view, 15° up")
        attach(app, "panorama-looked-right-up")
        element(app, "panoramaRecenter").tap()
        expectHeading(stage, "Facing the start view")

        // The hotspot opens the same card as on a flat photo.
        XCTAssertTrue(hotspot.waitForExistence(timeout: 5))
        hotspot.tap()
        let cardTitle = element(app, "hotspotCardTitle")
        if !cardTitle.waitForExistence(timeout: 3) { hotspot.tap() }
        XCTAssertTrue(cardTitle.waitForExistence(timeout: 5))
        settle()
        element(app, "hotspotCardDone").tap()
        XCTAssertTrue(cardTitle.waitForNonExistence(timeout: 5))

        // A (north at yaw 0) → link at yaw +90 (east) → B (north at yaw 90) opens facing east = yaw 180.
        tapLink(app, "0008c1", label: "To test pattern B →", expectTitle: "Stop 2 of 2 · Test pattern B")
        expectHeading(element(app, "panoramaStage"), "Facing away from the start view")
        settle(seconds: 6) // test pattern drawing + texture upload
        attach(app, "panorama-b-arrived-facing-east")
        // Back: B's link at yaw 0 (west) → A at yaw −90.
        tapLink(app, "0008c2", label: "Back to test pattern A →", expectTitle: "Stop 1 of 2 · Test pattern A")
        expectHeading(element(app, "panoramaStage"), "Facing 90° left of the start view")

        element(app, "tourTextToggle").tap()
        XCTAssertTrue(element(app, "textTour").waitForExistence(timeout: 5))
        element(app, "tourTextToggle").tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        element(app, "tourClose").tap()
        XCTAssertTrue(app.tabBars.firstMatch.buttons["Explore"].waitForExistence(timeout: 5))
    }

    // MARK: Helpers

    /// The "Demo fixture" tag, whatever element type DesignSystem's `FixtureLabel` renders as (text or combined element).
    private func fixtureLabel(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Demo fixture, not real data")).firstMatch
    }

    private func expectHeading(_ stage: XCUIElement, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "value == %@", expected)
        let reached = XCTNSPredicateExpectation(predicate: predicate, object: stage)
        XCTAssertEqual(XCTWaiter().wait(for: [reached], timeout: 5), .completed,
                       "expected heading \(expected), got \(String(describing: stage.value))", file: file, line: line)
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func openEveryHotspot(_ app: XCUIApplication, stop: Int) throws {
        for (index, id) in Self.hotspotsByStop[stop].enumerated() {
            let hotspot = element(app, "tourHotspot-\(id)")
            XCTAssertTrue(hotspot.waitForExistence(timeout: 5), "hotspot \(id)")
            XCTAssertGreaterThanOrEqual(hotspot.frame.width, 43.99) // layout rounding
            XCTAssertGreaterThanOrEqual(hotspot.frame.height, 43.99)
            // Right after an accessibility audit or a cross-fade the first tap can be swallowed: wait until the
            // hotspot is hittable, and allow exactly one more tap if the card has not appeared (a broken button
            // still fails the second time).
            let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: hotspot)
            XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 5), .completed, "hotspot \(id) not hittable")
            hotspot.tap()
            let cardTitle = element(app, "hotspotCardTitle")
            if !cardTitle.waitForExistence(timeout: 3) {
                print("TOUR-UITEST retrying tap on hotspot \(id)")
                hotspot.tap()
            }
            XCTAssertTrue(cardTitle.waitForExistence(timeout: 5), "card for \(id)")
            XCTAssertTrue(fixtureLabel(app).exists, "card shows the Demo fixture label")
            if hotspot.label != "Information desk" {
                XCTAssertTrue(app.staticTexts["Community observation, not an official inspection"].exists)
            }
            settle() // sheet presentation animation: taps and pixel checks during it are unreliable
            if stop == 0 && index == 0 {
                attach(app, "hotspot-card")
                try audit(app)
            }
            element(app, "hotspotCardDone").tap()
            XCTAssertTrue(cardTitle.waitForNonExistence(timeout: 5))
        }
    }

    private func tapLink(_ app: XCUIApplication, _ suffix: String, label: String, expectTitle: String) {
        let button = element(app, "tourLink-\(Self.fixtureID(suffix))")
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertEqual(button.label, label)
        button.tap()
        let title = app.staticTexts["tourStopTitle"]
        let predicate = NSPredicate(format: "label == %@", expectTitle)
        let reached = XCTNSPredicateExpectation(predicate: predicate, object: title)
        XCTAssertEqual(XCTWaiter().wait(for: [reached], timeout: 5), .completed, "expected \(expectTitle), got \(title.label)")
    }

    /// Lets scrolling finish before an audit (the contrast check samples pixels).
    private func settle(seconds: TimeInterval = 1.0) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: seconds)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Runs Xcode's accessibility audit. Findings on elements that are scrolled off screen (frame outside the window)
    /// are logged and ignored: the audit samples their pixels where they are not drawn. Those parts are audited after
    /// scrolling them into view (testTextTourAtAX3). Every other finding fails the test.
    private func audit(_ app: XCUIApplication) throws {
        let window = app.windows.firstMatch.frame
        try app.performAccessibilityAudit { issue in
            let frame = issue.element?.frame ?? .zero
            let offscreen = issue.element != nil && !window.contains(frame)
            print("AUDIT-ISSUE type=\(issue.auditType) desc=\(issue.compactDescription) offscreen=\(offscreen) element=\(issue.element?.debugDescription ?? "nil")")
            return offscreen
        }
    }
}
