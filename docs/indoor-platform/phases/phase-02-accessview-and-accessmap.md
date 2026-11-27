# Phase 02 — AccessView and AccessMap integration (P0)

**State:** See STATUS for the viewer and route-card results

| | |
|---|---|
| Dependencies | Phase 01 |
| Implementation files | `TourFeature/Panorama*.swift`, `TourViewerView.swift`, `RouteFeature/RouteEntryView`, `AccessLens/ExploreTab.swift` |
| Migrations | none |
| Test command | `xcodebuild … test -only-testing:TourFeatureTests` (see 09) |

## Tasks

- P0: native 360° equirectangular viewer (gestures, accessible look buttons, spherical hotspots/links, heading preservation, 8K cap); directional-photo mode stays the existing flat viewer; `TourViewerView(tourID:initialNodeID:)` for journey preview; place-page route card with coverage.
- P1: gyro look-around (off by default; disabled with Reduce Motion); prefetch adjacent nodes.
- P2: cylindrical partial panoramas with known coverage.

## Acceptance criteria and evidence

- A second user can discover the venue, open its tour, look around within actual coverage, move between viewpoints and inspect observations. Flat photos: already met (P04 of the original plan). 360°: renderer + tests on a labelled TEST PATTERN only — no real panorama exists.

## Observed results

See 09.

## Risks

Memory on iPhone 13 unmeasured.

## Fallback

Text tour / flat photos remain available.
