import XCTest

/// Live 2.0 on the Simulator (no ARKit camera there): photo mode runs the real on-device segmentation model on a real,
/// people-free photo and draws object-shaped masks. Needs the model (scripts/fetch-live-models.sh) and a folder of
/// test photos passed as `TEST_RUNNER_LIVE_DEMO_PHOTOS=<folder>`; skipped otherwise. Saves a screenshot attachment.
final class LiveLensUITests: XCTestCase {
    func testPhotoModeDrawsOnDeviceMasksOnARealPhoto() throws {
        guard let folder = ProcessInfo.processInfo.environment["LIVE_DEMO_PHOTOS"], !folder.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_LIVE_DEMO_PHOTOS to a folder of people-free test photos.")
        }
        let photo = ProcessInfo.processInfo.environment["LIVE_DEMO_PHOTO"] ?? "chairs-walkway.jpg"
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ALUseFixtureServices", "YES", "-ALLensDemoPhotos", folder,
        ]
        app.launch()
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.buttons["Lens"].waitForExistence(timeout: 10))
        tabBar.buttons["Lens"].tap()
        if app.buttons["safety.continue"].waitForExistence(timeout: 5) { app.buttons["safety.continue"].tap() }
        if app.buttons["consent.allow"].waitForExistence(timeout: 5) { app.buttons["consent.allow"].tap() }

        let analyze = app.buttons["lens.analyzePhoto"]
        XCTAssertTrue(analyze.waitForExistence(timeout: 10))
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: analyze)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 10), .completed)
        analyze.tap()
        let item = app.buttons["Debug photo: \(photo)"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "debug photo listed")
        item.tap()

        let overlay = app.descendants(matching: .any)["lens.photo.segmentation"]
        XCTAssertTrue(overlay.waitForExistence(timeout: 60), "on-device segmentation finished")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "live-photo-\(photo)"
        shot.lifetime = .keepAlways
        add(shot)
        let info = XCTAttachment(string: overlay.label)
        info.name = "overlay-label-\(photo)"
        info.lifetime = .keepAlways
        add(info)
        if let expected = ProcessInfo.processInfo.environment["LIVE_DEMO_EXPECT"] {
            XCTAssertTrue(overlay.label.contains(expected), "overlay label: \(overlay.label)")
        }
    }
}
