# 03 — Product and UX

## 1. Modules over one shared dataset

| Module | Responsibility | Where |
|---|---|---|
| AccessMap | Venue search, personal status, entry points | `ExploreFeature` (existing) |
| AccessView | Captured viewpoints: photo walkthrough + native 360° viewer, hotspots, journey preview | `TourFeature` |
| AccessCapture | Guided capture, checkpoints, connections, evidence, publish | `CaptureFeature` (existing) + connection evidence API |
| AccessGraph | Versioned indoor graph | `src/indoor`, `place_graph_versions` |
| AccessPath | Profile-aware route assessment and manual navigation | engine `route.ts`, `RouteFeature` |
| AccessLens AR | Live local perception | `LensFeature`/`SpatialKit` (Path-first session) |
| AccessCommunity | Temporary barrier reports, confirmation | `barrier_reports`, `RouteFeature` reports |
| AccessBusiness | Future institutional workflows | not started (08) |

## 2. Core consumer flow

Explore (map) → place page → **Explore inside** (tour) / **Plan an accessible route** (RouteFeature card, shown only when a graph is published) → pick start + destination → result → **Preview journey** (route steps with "View photo" into the tour stop) → **Start navigation** (manual checkpoints). Contribution tools stay secondary (Capture tab, contributor-only buttons).

## 3. Place page additions

- Route card: "Plan an accessible route" + coverage line ("8 checkpoints · 2 connections · schematic") + current conditions ("2 reports, 1 unconfirmed").
- Separate concepts (never combined into one score): personal compatibility (existing suitability), evidence coverage (graph coverage), critical blockers (route result), current conditions (reports), imagery date (tour capture time).

## 4. Result wording

| Status | Headline | Never say |
|---|---|---|
| verified_route | "Route with verified conditions for your needs" | "safe", "accessible", "guaranteed" |
| route_with_unknowns | "Possible route — some conditions are not verified" | — |
| no_compatible_route | "No route matches your needs in the mapped data" + plain-language blockers | "inaccessible venue" (only the mapped part is known) |
| not_connected | "These points are not connected in the mapped data yet" | — |

Always shown: which of the user's settings were applied ("Using: step-free, clear width 80 cm — your settings"), graph version, "conditions as of", and "Prototype guidance from mapped data. Not a safety guarantee — check conditions on site."

Assessment rows use icon **and** text: ✓ verified, ? not verified, ✕ does not match, ⓘ note. Colour is never the only signal.

## 5. Accessibility of the app itself

Large targets (≥ 44 pt), VoiceOver labels in reading order, Dynamic Type, reduced-motion alternatives (no animated transitions, gyro look-around off), English + Turkish for every string, non-AR list alternatives for every spatial view (route steps, schematic floors, text tour). The user never has to hold the camera up or walk to use the planner or preview.

## 6. Evidence labels used everywhere

observed · measured (with method) · contributor-confirmed · expert-reviewed (verifier role) · uncertain/unknown · stale (needs recheck) · unavailable · Demo fixture · Test report.
