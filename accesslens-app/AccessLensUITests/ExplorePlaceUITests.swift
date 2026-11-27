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
                // Unresolvable nodes, or text scrolled under the translucent tab bar (sampled through the glass).
                guard let element = issue.element else { return true }
                let tabBar = app.tabBars.firstMatch
                return tabBar.exists && element.frame.intersects(tabBar.frame)
            default:
                return false
            }
        }
    }
}
