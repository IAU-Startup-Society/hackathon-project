# 05 — Mobility constraints and routing

## 1. Profiles in Lens

- Source: the active AccessDNA profile (`NeedsProfileBody`), else **Wheelchair (default)** = the manual-wheelchair template (step-free required, no width), labelled as a default; or a template chosen in Lens ("Assess for…"). Nothing about the person's body or device is inferred.
- Used: `stepFreeRequired` (stairs end the passage as *not step-free*; for other profiles "level change"), `clearWidthM` = the person's own `aidClearWidthCm`, else the **0.9 m analysis width** labelled "not your measurement" (Live 2.0 D-L2-09, unchanged).
- Profile changes re-plan immediately with the new width; observations (the ground grid) are unchanged.
- The profile never leaves the phone for local analysis; the live cloud call sends only need codes (Live 2.0).

## 2. Local candidate passage (implemented)

### 2.1 Inputs and states
Ground cell states: `unknown` · `observedFloor` · `occupied` · `levelChange` · `doorway`. There is no `measuredEligible` state in Lens: nothing on the phone measures clearance, slope or thresholds to a verifiable standard.

### 2.2 Footprint and inflation
Circumscribed-disc approximation: radius = analysis width / 2 + 0.1 m margin, applied to hard evidence. Limitation: a point-robot path with a disc footprint ignores length and turning space — tight turns can be reported passable when a long wheelchair cannot make them (false clear risk, 10 §1). Orientation-aware/swept checks are P1.

### 2.3 Planning
Dijkstra on feasible cells (8-connected, diagonal only if both orthogonal neighbours are feasible), small lateral cost; goal = reachable cell furthest ahead minus 0.6 × |lateral| (prefer the way ahead); line-of-sight smoothing re-checked cell by cell. Bend reported when the passage leaves the centre line by > 0.5 m — an alternative "around" an object is only reported through observed, feasible floor.

### 2.4 Relevance (replaces the heading band)
- Metric: object floor points within half-need + 0.15 m of the centre line → `inPassage`; within half-need + 0.5 m of the end point while the passage ends at an object/person/stairs/doorway/narrowing → `endsPassage`; else `outside` (quiet).
- Image only: footprint near the band's top across its end span → `endsPassage`; inside the band below its top → `inPassage`; else `outside`.
- Then the Live 2.0 rules decide red vs amber (red still needs metric geometry, confirmation, normal tracking and a known class or cloud corroboration).

### 2.5 Re-planning
Every inference (~5–12 Hz target, adaptive). A different result kind must repeat once before it replaces the shown one, except **blocked, which is shown at once** (invalidation beats smoothness). World-anchored drawing keeps the line steady between inferences.

### 2.6 Tests (deterministic)
Open corridor; chair across; chair outside the inflated corridor; 0.5 m gap not passed with 0.9 m width; 1.0 m gap passed with 0.6 m and not with 1.2 m (profile switch); unknown band never crossed; stairs; no floor near start; blocked right away (no start beyond the chair); bend around an obstacle keeping clearance; grid hysteresis, expiry to unknown, level change clears; projection geometry in portrait; near-plane clipping. See `Tests/SpatialKitTests/PathFirstTests.swift`.

## 3. Mapped indoor routing (AccessPath)

Owned and implemented by the indoor-platform session: deterministic, profile-aware routing over published indoor graphs (`accesslens-backend/packages/engine/src/route.ts`, contracts `indoor.ts`, `src/indoor/`, iOS `RouteFeature`), with an explicit no-verified-route result. See [docs/indoor-platform/](../indoor-platform/). Agreed boundaries (2026-11-28):

- Lens never draws a destination route or arrows; RouteFeature shows "watch for temporary obstacles; use Lens for live hints" as text.
- A live Lens observation never rewrites a mapped edge; it is ephemeral unless captured and reviewed through the existing capture flow.
- Both use the wording "observed candidate passage" vs "verified mapped route".
- A launch hook from a route into Lens is possible later (an environment closure in the app target); not built now.

Real data note (dev database, 2026-11-28): T Blok has 8 active checkpoints and 2 connections, both `stairs`; any wheelchair route there is honestly "no verified route" until step-free connections are recorded.
