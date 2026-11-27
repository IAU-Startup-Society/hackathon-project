# AccessLens App

AccessLens iOS app (Swift / SwiftUI, iOS 26 SDK).

Design and UX: [../docs/accesslens/04-ux-and-design-system.md](../docs/accesslens/04-ux-and-design-system.md), requirements: [../docs/accesslens/02-product-requirements.md](../docs/accesslens/02-product-requirements.md).

## Build and run

- Open `AccessLens.xcodeproj` (generated from `project.yml`; after editing it run `xcodegen generate`). The first time, Xcode asks you to **Trust & Enable** the `OpenAPIGenerator` package plugin. On the command line, pass `-skipPackagePluginValidation` to `xcodebuild`.
- Schemes: **AccessLens** (Debug, simulator → `http://127.0.0.1:3310`) and **AccessLens Demo** (Demo, physical iPhone → HTTPS tunnel).
- Device signing: copy `Config/Signing.local.xcconfig.example` to `Config/Signing.local.xcconfig` and set `DEVELOPMENT_TEAM` and `BUNDLE_ID_SUFFIX`. This file is gitignored.
- Tunnel URL: create `Config/Demo.local.xcconfig` (gitignored) containing `API_BASE_URL = https:/$()/<name>.trycloudflare.com`. The Me tab shows which URL the build uses.
- Contract: `AccessLensKit/Sources/APIClient/openapi.json` is a copy of `accesslens-backend/packages/contracts/openapi.json`. Refresh it with `scripts/sync-openapi.sh`; `APIClientTests` fail while the copy is stale.
- Tests: `xcodebuild -project AccessLens.xcodeproj -scheme AccessLens -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation test` runs the app, UI and package tests.

## Tours (AccessView) — Debug launch arguments

Set these in the scheme's Run → Arguments (Debug builds only; ignored in Demo/Release):

| Argument | Effect |
|---|---|
| `-ALUseFixtureServices YES -ALOpenFixtureTour YES` | Opens the labelled fixture tour (FX-01, drawn "SAMPLE IMAGE" pictures) full screen, without a backend — used by `TourViewerUITests` |
| `-ALTourDebugCoordinates YES` (or long-press the stop title) | Tour authoring: every tap on a photo shows and logs its normalised position, e.g. `TOUR-ANCHOR node=<id> {"kind":"image","x":0.412,"y":0.633}` (os_log category `tour-authoring`). Copy the anchor into the tour manifest in `accesslens-backend/seed/pilot/tours/` and reload it with `pnpm tour:load` |

Tours are reached from `TourEntryView(placeID:)` (TourFeature). Links in a tour only show where the next photo was taken; they never say a route is passable.
