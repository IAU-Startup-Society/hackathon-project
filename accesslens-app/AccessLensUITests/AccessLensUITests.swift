import XCTest

/// Launch smoke test + accessibility audits of the Phase 01 screens (04 §8, 11 §3).
@MainActor
final class AccessLensUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTabsExploreListAndBuildBadge() throws {
        let app = XCUIApplication()
        // The simulator may run in Turkish; assert on the English development-language strings.
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ALUseFixtureServices", "YES"]
        app.launch()

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.buttons["Explore"].waitForExistence(timeout: 10))
        XCTAssertTrue(tabBar.buttons["Lens"].exists)
        XCTAssertTrue(tabBar.buttons["Me"].exists)

        // Pre-contract shell runs on fixtures, which must carry the "Demo fixture" label.
        // Phase 03: Explore opens on the map; the List view shows the same places as rows.
        let listMode = app.segmentedControls["explore.mode"].buttons["List"]
        XCTAssertTrue(listMode.waitForExistence(timeout: 10))
        listMode.tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "FX-01")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("Demo fixture"), "row label: \(row.label)")
        try audit(app)

        tabBar.buttons["Lens"].tap()
        XCTAssertTrue(app.navigationBars["Lens"].waitForExistence(timeout: 5))
        try audit(app)

        tabBar.buttons["Me"].tap()
        let badge = app.descendants(matching: .any)["buildBadge"]
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        XCTAssertTrue(badge.label.contains("DEBUG · local"), "badge label: \(badge.label)")
        XCTAssertTrue(badge.label.contains("127.0.0.1"), "badge label: \(badge.label)")
        try audit(app, allowDynamicTypeBelowFoldInLists: true)
    }

    /// Runs Xcode's accessibility audit. `allowDynamicTypeBelowFoldInLists` tolerates the Dynamic Type finding the
    /// audit raises for the last rows of a scrolling list that end up under the floating tab bar at accessibility
    /// sizes; those rows stay reachable by scrolling (checked by screenshot at AX-XXXL, 2026-11-27). Every other
    /// finding fails the test.
    private func audit(_ app: XCUIApplication, allowDynamicTypeBelowFoldInLists: Bool = false) throws {
        try app.performAccessibilityAudit { issue in
            print("AUDIT-ISSUE type=\(issue.auditType) desc=\(issue.compactDescription) element=\(issue.element?.debugDescription ?? "nil")")
            guard allowDynamicTypeBelowFoldInLists, issue.auditType == .dynamicType, let element = issue.element else { return false }
            let list = app.collectionViews.firstMatch
            return list.exists && list.frame.contains(element.frame) && element.frame.minY > list.frame.midY
        }
    }
}
