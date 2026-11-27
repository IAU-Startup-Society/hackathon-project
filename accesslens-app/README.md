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
