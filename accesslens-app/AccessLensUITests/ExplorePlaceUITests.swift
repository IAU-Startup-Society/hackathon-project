import XCTest

/// Phase 03: Explore list → fixture place → personal result → switch profile via the chip → result updates.
/// Runs on labelled fixtures (`FakeSuitabilityService`): the statuses come from canned fixture lines, not the engine.
@MainActor
final class ExplorePlaceUITests: XCTestCase {
    static let fixturePlaceID = "00000000-0000-7000-8000-0000000000f1"

    override func setUp() {
        continueAfterFailure = false
    }

    func testExploreListPlaceDetailAndProfileSwitch() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-ALUseFixtureServices", "YES", "-ALSeedProfiles", "YES",
        ]
        app.launch()

        // Map is the default; the same places are in the list.
        let listButton = app.segmentedControls["explore.mode"].buttons["List"]
        XCTAssertTrue(listButton.waitForExistence(timeout: 10))
        listButton.tap()
        let row = app.buttons["explore.row-\(Self.fixturePlaceID)"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("Can't confirm your must-haves"), "row label: \(row.label)")
        XCTAssertTrue(row.label.contains("Demo fixture"), "row label: \(row.label)")
        try audit(app)

        XCTAssertTrue(row.waitForExistence(timeout: 5), "row gone after the audit")
        row.tap()
        let status = app.descendants(matching: .any)["place.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "Can't confirm your must-haves")
        XCTAssertTrue(app.staticTexts["place.leadReason"].label.contains("not measured yet"), app.staticTexts["place.leadReason"].label)
        try audit(app)

        // Switch to "Dad" (walker): the result is re-evaluated.
        // The place page's own chip (Explore's chip stays in the hierarchy under the pushed page).
        XCTAssertTrue(app.buttons["profileSwitcherChip"].firstMatch.waitForExistence(timeout: 5))
        let chip = try XCTUnwrap(app.buttons.matching(identifier: "profileSwitcherChip").allElementsBoundByIndex.first { $0.isHittable })
        XCTAssertTrue(chip.label.contains("Me"), "chip: \(chip.label)")
        chip.tap()
        let dad = app.buttons["Dad"].firstMatch
        XCTAssertTrue(dad.waitForExistence(timeout: 5))
        dad.tap()
        let updated = NSPredicate(format: "label == %@", "Meets your must-haves")
        expectation(for: updated, evaluatedWith: status)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(chip.label.contains("Dad"), "chip: \(chip.label)")

        // All reasons, grouped, with the inactive width requirement explained.
        let all = app.descendants(matching: .any)["place.allReasons"].firstMatch
        let firstReason = app.descendants(matching: .any)["reason-R01"]
        for _ in 0..<3 where !firstReason.exists {
            if !all.isHittable { app.swipeUp() }
            all.tap()
            _ = firstReason.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(firstReason.exists)
        let inactive = app.descendants(matching: .any)["inactive-R04"]
        for _ in 0..<4 where !inactive.exists { app.swipeUp() }
        XCTAssertTrue(inactive.exists, "R04 needs the width, which the walker template leaves empty")
        try audit(app)
    }

    /// P05-T02 cross-links on fixtures: place page → tour entry (extra-sections slot) → viewer → hotspot → observation
    /// card with feature, what was seen, tier, observed date and the Demo fixture label.
    func testPlaceToTourToHotspotObservationCard() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-ALUseFixtureServices", "YES", "-ALSeedProfiles", "YES",
        ]
        app.launch()

        let listButton = app.segmentedControls["explore.mode"].buttons["List"]
        XCTAssertTrue(listButton.waitForExistence(timeout: 10))
        listButton.tap()
        let row = app.buttons["explore.row-\(Self.fixturePlaceID)"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["place.status"].waitForExistence(timeout: 10))

        // The tour entry sits in the place page's extra-sections slot, under the personal result.
        let tourEntry = app.buttons["tourEntry-00000000-0000-7000-8000-0000000004f1"]
        for _ in 0..<6 where !(tourEntry.exists && tourEntry.isHittable) { app.swipeUp() }
        XCTAssertTrue(tourEntry.isHittable, "tour entry on the place page")
        try audit(app) // place page lower half: tour entry, "What's here" with the verification note

        tourEntry.tap()
        let title = app.staticTexts["tourStopTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertEqual(title.label, "Stop 1 of 3 · Sample entrance")

        // Door hotspot (contributor confirmed) → observation card.
        let door = app.descendants(matching: .any)["tourHotspot-00000000-0000-7000-8000-0000000005b1"].firstMatch
        XCTAssertTrue(door.waitForExistence(timeout: 5))
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: door)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 5), .completed)
        door.tap()
        let cardTitle = app.staticTexts["hotspotCardTitle"]
        if !cardTitle.waitForExistence(timeout: 3) { door.tap() } // first tap after the cover animation can be swallowed
        XCTAssertTrue(cardTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(cardTitle.label, "Door")
        XCTAssertTrue(app.staticTexts["Demo fixture, not real data"].exists, "fixture label")
        XCTAssertTrue(app.staticTexts["What was seen"].exists)
        XCTAssertTrue(app.staticTexts["Manual swing door"].exists, "attributes")
        XCTAssertTrue(app.staticTexts["Confirmed by the contributor"].exists, "tier")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Observed ")).firstMatch.exists, "observed date")
        app.descendants(matching: .any)["hotspotCardDone"].firstMatch.tap()
        XCTAssertTrue(cardTitle.waitForNonExistence(timeout: 5))

        // Stairs hotspot: step count and handrails, not confirmed yet.
        let stairs = app.descendants(matching: .any)["tourHotspot-00000000-0000-7000-8000-0000000005b2"].firstMatch
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: stairs)], timeout: 5), .completed)
        stairs.tap()
        if !cardTitle.waitForExistence(timeout: 3) { stairs.tap() }
        XCTAssertTrue(cardTitle.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 steps visible"].exists)
        XCTAssertTrue(app.staticTexts["Not confirmed yet"].exists)
        app.descendants(matching: .any)["hotspotCardDone"].firstMatch.tap()
        XCTAssertTrue(cardTitle.waitForNonExistence(timeout: 5))

        // Closing the tour returns to the place page.
        app.descendants(matching: .any)["tourClose"].firstMatch.tap()
        XCTAssertTrue(tourEntry.waitForExistence(timeout: 5))
    }

    /// Same policy as `ProfilesUITests` (see there): Dynamic Type findings on navigation-bar buttons and lower-half
    /// list rows, and contrast findings that name no element, are tolerated; everything else fails.
    private func audit(_ app: XCUIApplication) throws {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: 1.5)
        try app.performAccessibilityAudit { issue in
            print("AUDIT-ISSUE type=\(issue.auditType) desc=\(issue.compactDescription) detail=\(issue.detailedDescription) element=\(issue.element?.debugDescription ?? "nil")")
            switch issue.auditType {
            case .dynamicType:
                guard let element = issue.element else { return false }
                let list = app.collectionViews.firstMatch
                let inNavigationBar = element.elementType == .button
                    && app.navigationBars.allElementsBoundByIndex.contains { $0.frame.contains(element.frame) }
                let lowerListRow = list.exists && list.frame.contains(element.frame) && element.frame.minY > list.frame.midY
                return inNavigationBar || lowerListRow
            case .contrast:
                // Unresolvable nodes, or text scrolled under the translucent tab bar (sampled through the glass), or
                // within the iOS 26 scroll-edge fade just above it (P05-T09: "The same for everyone" caption at
                // y≈833 pt; the same style higher up the page passes).
                guard let element = issue.element else { return true }
                let tabBar = app.tabBars.firstMatch
                guard tabBar.exists else { return false }
                return element.frame.intersects(tabBar.frame) || element.frame.maxY > tabBar.frame.minY - 60
            default:
                return false
            }
        }
    }
}
