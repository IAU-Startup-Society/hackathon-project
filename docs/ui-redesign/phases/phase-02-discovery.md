# Phase 02 — Discovery (Explore + place page)

| | |
|---|---|
| Scope | Explore map/list/search/filters/pin card; place page header, personal summary, access details, route chain, visitor experiences, sources |
| Source files | `ExploreFeature/ExploreView.swift`, `ExplorePlaceViews.swift`, catalog; `PlaceFeature/PlaceDetailView.swift`, `RouteChainSection.swift`, catalog; tests `PlaceFeatureTests.swift`, `RouteChainTests.swift` |
| Status | **Implemented — simulator-verified** (live local API `127.0.0.1:3310`, real İAÜ T Blok data, EN) |

## What changed (spec: [05 §1–2](../05-screen-specifications.md))

- Floating search ("Where are you going?") + filter menu (indoor tour, categories present) over a full-bleed map; notices instead of banners.
- Pins: status glyph on status colour with a profile, category glyph on ink without; selected pin grows and shows its name.
- Pin card replaces the modal preview sheet; one primary action "View place".
- Map controls (compass, my location) moved to a bottom-right column next to the Map/List switch (they had rendered under the status bar once the map went full-bleed — found in screenshot review).
- List: category tiles, quiet meta line, status only with a profile, "N places · nearest first" (English plurals).
- Place page: lime category tile + large name; navigation-bar title appears only after scrolling; "For your needs" card with status stripe, lead reason, entrance tile, coverage meter, reasons on demand; extra-sections slot no longer wrapped (no card-in-card); "Access details" per checkpoint with provenance stated once per group when identical; route chain as a neutral numbered rail.

## Defects found in screenshot review and fixed

| Defect | Evidence | Fix |
|---|---|---|
| Location button under the status bar | `en-01` (r1) | Scoped map controls in the bottom column |
| "0 ft" distance at the place | `en-02` (r1) | Distances under 20 m are not shown |
| "1 places" | `en-03` (r2) | English plural variations |
| Same provenance repeated on every fact | `en-06…08` (r1) | Stated once per group when identical |
| List count header failed the contrast audit (pinned header over material) | test-run-3 | Header is now an ordinary row |
| Place title in a custom principal item did not scale | test-run-3 | System navigation title, set after scroll |

## Tests

`PlaceFeatureTests` (string keys renamed: "Access details"), `RouteChainTests` (fact overflow line), `ExploreViewModelTests` unchanged — all pass. UI: `ExplorePlaceUITests.testExploreListPlaceDetailAndProfileSwitch` **passes** (with audits); `testPlaceToTourToHotspotObservationCard` — see [08 §3](../08-validation-and-screenshot-review.md).
