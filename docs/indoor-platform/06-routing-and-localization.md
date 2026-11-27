# 06 — AccessPath routing and indoor localization

## 1. Principles

Routing is deterministic code ([`route.ts`](../../accesslens-backend/packages/engine/src/route.ts), engine `route-1.0.0`), never a language model. It runs over the newest published graph version (04 §3), the currently published, human-reviewed evidence and current reports. The same input always gives the same output (ties broken by checkpoint and connection id; tested by shuffling inputs).

## 2. Profile → constraints

Routes read the user's existing AccessDNA profile (catalog `2026.11-1`), not a mobility-aid stereotype. A requirement contributes only when it is switched on **and** its parameter is set (08 §3 of the original engine doc):

| Factor | From | Applied to |
|---|---|---|
| steps | R01 + `maxSteps` | `stairs`/`escalator` connections; step counts at checkpoints; a start entrance recorded as not step-free |
| ramp_slope | R03 + `maxRampSlopePercent` | `ramp` connections (`ramp.slope_percent` measurements) |
| clear_width | max(R09, R04) + `aidClearWidthCm` | walkway/door/ramp/elevator/platform-lift connections; checkpoints that have a recorded door |
| obstruction | R10 | active obstruction observations |
| surface | R12 | `surface.condition` |

Templates leave `aidClearWidthCm` empty on purpose ("we do not guess mobility-aid widths"): until the user enters their width, width is not checked — and the response lists exactly which constraints were applied (`constraints[]`) so the UI can say so.

## 3. Assessment rules

Every connection and checkpoint gets assessments `{factor, state, severity, reason, value, limit, evidence ids}`:

| Situation | Result |
|---|---|
| Stairs/escalator and `maxSteps = 0` | conflict `STAIRS_NOT_STEP_FREE` / `ESCALATOR_NOT_STEP_FREE` (a stairs connection has ≥ 1 step by definition) |
| Stairs with a known step count | within limit → satisfied; over → `STEPS_EXCEED_LIMIT` |
| Stairs, `maxSteps > 0`, count unknown | unknown `STEP_COUNT_UNKNOWN` |
| Measured width / slope | via the resolver's `judgeMeasurements` with method uncertainty: pass / fail / borderline / conflicting. Only accepted methods count (tape, laser, digital level, inclinometer app, venue declared); visual and AR estimates are stored but ignored |
| No width/slope measurement | unknown `WIDTH_UNKNOWN` / `RAMP_SLOPE_UNKNOWN` with detail (`NO_MEASUREMENT`, `METHOD_NOT_ACCEPTED`, `EVIDENCE_STALE`…) |
| Connection `mode = unknown` | unknown for everyone (`CONNECTION_MODE_UNKNOWN`) |
| Elevator status | observed `out_of_service` → blocking conflict; `operational` (30-day operational window) → satisfied; nothing recent → caveat `ELEVATOR_STATUS_NOT_RECENTLY_CONFIRMED` |
| Confirmed closure report (blocked path, closed door/entrance, construction, elevator outage on an elevator) | blocking conflict — excluded for everyone |
| Confirmed non-closing report; unconfirmed report; stale report | unknown (`REPORT_CONFIRMED_CONDITION`, `REPORT_UNCONFIRMED`, `REPORT_STALE`) |
| Threshold observation | caveat `THRESHOLD_PRESENT` (no threshold parameter exists in the profile yet) |

Severity: `blocking` (everyone) or the profile importance. **Critical/blocking conflict → excluded. Critical/blocking unknown → the edge may only be used in a "route with unknowns". Important/preferred conflict → allowed, counted as a mismatch, penalised.**

## 4. Search and result

1. **Verified route** — Dijkstra over arcs whose assessments are all known-good for critical needs. Cost = 1 per hop + mismatch penalties (important 4, preferred 1). No distances are invented: `lengthM` is reported only when every connection on the route has a recorded length.
2. **Route with unknowns** — same, allowing unknown arcs at +3 each.
3. If a verified route exists and a route with fewer hops exists only through unknowns, it is returned as `alternative`, labelled separately — never merged. A longer verified route outranks a shorter unverified one.
4. No route: if the checkpoints are connected at all ignoring the profile, status `no_compatible_route` with `blockers` (the hard conflicts on the shortest mapped path) and `blockedPath` (explanation only, never instructions). Otherwise `not_connected` ("not connected in the mapped data yet").

Statuses: `verified_route`, `route_with_unknowns`, `no_compatible_route`, `not_connected`, `same_checkpoint`. Wording rules: never "safe route", never "100% accessible"; "verified" always means "verified conditions for your settings in the mapped data".

Tested decisions (26 engine unit tests + 9 integration tests, [09](09-test-and-performance-report.md)): step-free avoids stairs and takes the longer elevator route; stairs-only → no compatible route; step limits; escalators; non-step-free start entrance; missing widths cannot be silently approved; critical narrow door excluded; important narrow passage = listed mismatch; conflicting measurements unknown; unknown mode; verified vs shorter-unknown alternative; ramp slope pass/fail/unknown; confirmed outage removes the only step-free route; unconfirmed/stale reports → unknown; closure for everyone; elevator status caveat and observed outage; one-way edges; disconnected nodes; lengths only when complete; determinism; tie-breaks; unpublished evidence ignored; profile change changes route.

## 5. Indoor positioning and AR gating

| Level | What it needs | Status |
|---|---|---|
| L0 Remote preview | Published graph + tour | **Built** (journey preview from route steps → tour stops) |
| L1 Manual checkpoint navigation | User confirms "I'm at <checkpoint>" | **Built** in RouteFeature: current step, next instruction from mode + names only, "I'm not sure where I am" → re-select checkpoint, pause/resume, report a problem here |
| L2 QR / marker identifies a checkpoint | Printed code at an authorised checkpoint | P1, not built. A QR identifies a checkpoint but gives **no heading or 6-DoF pose** (02 §4, IP sources); VisionKit `DataScannerViewController` is supported on iPhone 13 (A12+) |
| L3 Marker-aligned AR | Known physical marker pose in a venue frame + ARKit image tracking with true physical size | Not built — **no venue coordinate frame exists** (04 §2) |
| L4 ARWorldMap relocalization | Saved world map of the same space | Research only; relocalization can stay "relocalizing" indefinitely when the environment changed |

Because no checkpoint has venue-local coordinates, a route ribbon or arrow cannot be anchored to real geometry. **The app therefore draws no AR route guidance** and says so: "AR guidance needs an aligned venue map; use these steps." This is the honest fallback the master prompt requires; it is not a missing polish item. Indoor GPS is never used for placement.

Live Lens (owned by the Path-first session) may still surface possible temporary obstacles near the user; it is an "observed candidate passage", strictly separate from the "verified mapped route". The cloud never suppresses a local hazard.
