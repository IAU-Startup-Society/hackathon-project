import XCTest

/// Needs profiles (Phase 03, 04 §5.1–5.2): template picker → editor → saved and active; accessibility audits.
@MainActor
final class ProfilesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testCreateProfileFromTemplate() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-ALUseFixtureServices", "YES", "-ALInMemoryProfiles", "YES",
        ]
        app.launch()

        app.tabBars.firstMatch.buttons["Me"].tap()
        let entry = app.buttons["me.needsProfiles"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(entry.label.contains("Not set up"), "entry label: \(entry.label)")
        entry.tap()

        // No profile yet → template picker with the consent wording.
        let card = app.buttons["template.manual_wheelchair"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("Manual wheelchair"), "card label: \(card.label)")
        XCTAssertTrue(card.label.contains("Must-have"), "card label: \(card.label)")
        try audit(app)
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: card)
        waitForExpectations(timeout: 5)
        card.tap()

        // Redesign (docs/ui-redesign/05 §6): step 2 of 2 reviews the template before saving; the full editor is one
        // tap away ("Customize every need"). Defaults are labelled; the width need is flagged as needing a value.
        let customize = app.buttons["profileReview.customize"]
        XCTAssertTrue(customize.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["profileReview.save"].exists)
        let stepsDefault = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Default: Maximum 0 steps")).firstMatch
        XCTAssertTrue(stepsDefault.exists, "template default is labelled as a default")
        try audit(app)
        for _ in 0..<5 where !customize.isHittable { app.swipeUp() } // actions sit at the end of the review
        customize.tap()

        // Editor: width is empty, so the width needs are flagged; Save is still allowed (they stay inactive).
        let save = app.buttons["profileEditor.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        let stepsRow = app.descendants(matching: .any)["requirement.R01"]
        XCTAssertTrue(stepsRow.exists)
        XCTAssertEqual(stepsRow.label, "Steps I can manage at the entrance")
        XCTAssertEqual(stepsRow.value as? String, "Must-have. Maximum 0 steps")
        XCTAssertTrue(app.descendants(matching: .any)["requirement.R04.needsParameter"].exists)
        try audit(app)

        // Invalid width is rejected inline and blocks saving.
        let width = app.textFields["profileEditor.aidClearWidthCm"]
        for _ in 0..<5 where !width.isHittable { app.swipeUp() }
        width.tap()
        width.typeText("0")
        XCTAssertFalse(save.isEnabled)
        width.typeText("\u{8}85")
        XCTAssertTrue(save.isEnabled)
        save.tap()

        // Back on the list: the new profile is active.
        let row = app.buttons["profiles.row.Me"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Active"), "row label: \(row.label)")
        try audit(app)
    }

    /// Same policy as `AccessLensUITests` (the Dynamic Type finding for list rows in the lower half, which end up
    /// under the floating tab bar at accessibility sizes), plus two system findings:
    /// - Dynamic Type on navigation-bar buttons (Cancel/Save): UIKit draws them at a fixed size and offers the
    ///   Large Content Viewer instead.
    /// - Contrast findings the audit cannot resolve to any element ("Contrast failed for
    ///   SwiftUI.AccessibilityNode", `element == nil`). On Xcode 26.4 / iOS 26 simulator their number changes from run
    ///   to run for the identical screen (1–5), including after removing every decorative glyph, so they do not point
    ///   at a fixable element. A finding on text scrolled under the translucent tab bar is also tolerated (the audit
    ///   samples the glass). Every other contrast finding that names an element still fails; the colour tokens
    ///   themselves are checked by DesignSystemTests (WCAG maths). Re-check manually with Accessibility Inspector.
    private func audit(_ app: XCUIApplication) throws {
        // Let push/sheet transitions finish: the audit samples pixels, and half-faded text fails contrast.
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
