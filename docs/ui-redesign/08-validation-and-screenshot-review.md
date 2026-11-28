# 08 — Validation and screenshot review

## 1. How screenshots are produced (real renders only)

- Driver: `AccessLensUITests/AccessLensUITests.swift` → `RedesignScreenshotTests.testCaptureRedesignScreens`. It is **skipped** in normal runs; it runs only when the test runner gets `TEST_RUNNER_AL_SCREENSHOT_DIR`. It walks Explore map → pin card → list → place page (scrolled) → tour → search → Lens (consent, photo mode) → Me → profiles → template picker → review → editor and writes PNGs (1170×2532) from `XCUIScreen`.
- Simulator: dedicated "AL Redesign (17e)" (`AEAECB52-…`), iPhone 17e, iOS 26.4, 390×844 pt (iPhone 13 class). Location set to T Blok (`40.989583, 28.796667`). A dedicated device was created after the shared 17e collided with another session's test runs.
- Data: the local API on `127.0.0.1:3310` (real İAÜ T Blok place, 8 published observations, published 10-stop walkthrough). Profiles: the seeded "Me" (manual wheelchair) and "Dad" (walker), labelled fixtures.
- Command:

```sh
TEST_RUNNER_AL_SCREENSHOT_DIR=<out> TEST_RUNNER_AL_SCREENSHOT_LANG=en \
xcodebuild -project AccessLens.xcodeproj -scheme "AL Redesign Tests" \
  -destination "platform=iOS Simulator,id=<udid>" -derivedDataPath DerivedData/ui \
  -skipPackagePluginValidation test -only-testing:AccessLensUITests/RedesignScreenshotTests
```

`AL Redesign Tests` is a local (gitignored `xcuserdata`) copy of the shared scheme without `APIClientTests` and `RouteFeatureTests`, which did not compile at the time because of another session's work in progress (both were fixed later in `a17fe01`); the shared scheme works the same once the tree compiles.

- **Before:** the founder's 57 screenshots (`~/Desktop/accesslens-ekranlar/`, 2026-11-28 02:02–02:21, same code minus this redesign; they show the labelled FX-01 fixture place, the after shots show the real T Blok place). **After:** [`screenshots/`](screenshots/) — `after-en-light/` (600 px JPEG per screen), contact sheets `sheet-en-light`, `sheet-tr-light`, `sheet-en-dark`, `sheet-en-ax` (Accessibility L text), and `before-after-1/2`.
- **Not committed on purpose:** frames that show the real T Blok tour photos (`09-tour` in every variant). Venue photos are kept out of git (they live in media storage only); those frames were reviewed locally and are described in §2.

## 2. Review rounds and what each found

| Round | Screens | Defects found → fixed |
|---|---|---|
| r1 (02:47) | Explore, place, tour | Map location button under the status bar → scoped controls bottom-right · "0 ft" → hide < 20 m · provenance repeated on every fact → once per group · tour hotspot overlapping a link marker → overlap avoidance (after the tour session released the file) |
| r2 (02:56) | + search, Me, profiles | "1 places" → plurals · "Language / Language" duplicate on Me → header removed · simulator location lost on a new device → set before each run |
| r3 (03:38) | + Lens, editor | Selected Lens tab invisible over the camera (charcoal tint on dark glass) → lime tint on Lens · review action bar let a row show in the home-indicator strip → actions moved to the end of the review |
| r4 final (04:01–04:14) | 19 screens × EN light, TR light, EN dark, EN Accessibility L | TR: copy fits and wraps, *siz* voice consistent, "1 mekân" · Dark: coherent (lime primary with charcoal text, dark surfaces), Lens tab item visible · AX: pin card grew so tall the Map/List control slid under the tab bar → card shows only name, status and View place at accessibility sizes · Tour: "Entrance" hotspot now clear of the link label; link label wraps to 3 lines at AX L (readable) · Driver: first Map/List tap right after closing the card can land mid-animation (test timing, retried) |
| Audits (test runs 3–17) | all audited screens | "Set your needs" chip: Dynamic Type then contrast → wraps, stacks, charcoal CTA · list count header on a pinned material → ordinary row · custom title did not scale → system title · Lens photo-mode text clipped → wraps · photo-mode chips clipped next to Close → stacked · Me section header Dynamic Type → header removed · build badge under the tab bar → compact row |

## 3. UI tests and accessibility audits

Unit tests (Swift Testing), local scheme, final full run: **195 passed, 0 failed** (DesignSystem, Domain, Explore, Place, Profile, Capture, Lens, Tour, SpatialKit suites); after the tour commit `TourFeatureTests` 55/55.

| UI test (audits on) | Result |
|---|---|
| `testTabsExploreListAndBuildBadge` (Explore list, Lens, Me) | pass |
| `testExploreListPlaceDetailAndProfileSwitch` | pass |
| `TourViewerUITests.testFixtureTourLinksHotspotsTextTourAndAudits` | pass (with the dark immersive viewer) |
| `TourViewerUITests.testPanoramaTestPatternViewer` | pass |
| `testPlaceToTourToHotspotObservationCard` | fail — contrast, text under the navigation bar after the swipe |
| `ProfilesUITests.testCreateProfileFromTemplate` | fail — contrast, editor's "Name" header just under the navigation bar |
| `TourViewerUITests.testTextTourAtAX3` | fail — contrast, "Confirmed by the contributor" scrolled under the top bar at AX3 |
| `testLensFindingDetailMeasurementAudits` | fail — contrast, "Show suggested area" just under the sheet's navigation bar. Passed at 03:05 (test-run-3) and fails since ~03:45; the cause was not isolated (a dark tab-bar scheme was tried as the cause and reverted; the failure remained) | UI tests with `performAccessibilityAudit` (contrast, Dynamic Type, clipping, hit regions …) — the policies in the test files were **not changed**.

Remaining failures are all **contrast findings on text partly under an iOS 26 navigation bar** after the test scrolled (the scroll-edge fade): "Tours"/"See inside" heading after `ExplorePlaceUITests` swipes to the tour entry; the editor's "Name" header just below the bar in `ProfilesUITests`. The same text passes elsewhere on screen, and `DesignSystemTests` prove ≥ 4.5:1 for every text token on every surface. The repository already tolerates this finding next to the tab bar in `ExplorePlaceUITests`; tolerating it under the navigation bar too is a policy change left to the founder.

Tried and kept (they are better design regardless): iOS 26 *hard* scroll-edge style on the place page, Explore lists and the profile editor; opaque bottom bars; non-sticky review actions. Tried and reverted: a dark tab-bar scheme on Lens (suspected of darkening sheets presented from Lens).
