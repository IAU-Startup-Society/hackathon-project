# Phase 03 — Immersive experience (Lens, tour viewer)

| | |
|---|---|
| Scope | Lens chrome (with the Path-First session's HUD), tour viewer, tour entry |
| Source files | `LensFeature/LensScreen.swift`, `CloudConsent.swift`; `AccessLens/LensTab.swift`; `TourFeature/TourViewerView.swift`, `TourEntryView.swift`, `TourStrings.swift`, catalog; `Tests/TourFeatureTests/TourFeatureTests.swift` |
| Status | Lens chrome: **implemented, simulator-verified (photo mode)**. Tour viewer + entry: **implemented, simulator check in progress** (see STATUS). Physical device: **not verified** |

## Lens (HUD and overlay by `hackathon-11`, commit `134fbb7`, `381077c`)

Kept: single floor indicator, no fills, "Observed candidate — not a verified route", "Review (n)", every identifier. Changed here:
- Bottom buttons on a solid 72 % black scrim instead of material (white text ≥ 7:1 over any frame).
- Shutter: white ring around a lime disc — the one brand moment on the camera screen; disabled state on the scrim.
- "Stop moving" banner on the uncertain status colour (white on it 5.0:1) instead of raw orange; "Recorded demo result" and suggestion chips neutral; confirmed chip on the verified tint.
- Photo-mode status chips stacked (they clipped next to the new Close button — accessibility audit), chip text wraps.
- Tab bar uses the dark scheme on Lens: with charcoal as the light-mode tint the selected tab was invisible over the camera (found in screenshot `en-19`).
- Not done: hiding the tab bar while scanning (`LensScreen(onExit:)` exists) — existing UI tests navigate Lens → Me through the tab bar; changing that is a separate decision ([07 §4](../07-roadmap.md)).

## Tour viewer (`hackathon-19` released `6ca188b`)

- Photo and panorama modes render in the dark palette on black; bars blend into the stage (no white letterbox). Text tour stays in the app's normal appearance.
- Marker overlap: `AnchoredLayout.avoidingOverlap` moves a marker clear of one already placed (unit-tested).
- Tour entry → "See inside" section: one card per tour (lime kind tile, title, "Photo walkthrough · 10 stops", fixture label) with one primary **Explore inside** button (`tourEntry-<id>` kept). Subtitle: "Recorded photos, not a live view."
