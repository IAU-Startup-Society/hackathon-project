# STATUS — Indoor spatial platform

> **Last updated:** 2026-11-28 · Phases 00, 01 DONE · 02, 03, 05 code DONE (automated + simulator; not on a device) · 04 manual flow code done, AR **blocked** · 06 device/venue **blocked on the founder** · 07 research only.
> Verification levels: **A** automated · **L** live API on the Mac · **S** simulator/rendered · **D** iPhone 13 · **H** not measured.

## 1. What works, and how it was verified

| Capability | Level | Evidence |
|---|---|---|
| Versioned graph publication (immutable snapshots, restore as new version, contributor-only) | A, L | `indoor.test.ts`; T Blok v1 and FX-01 v1 published on the dev DB |
| Connection evidence (draft until publish, measurement validation, estimates ignored) | A, L | `indoor.test.ts`; FX-01 fixture widths |
| Deterministic profile-aware routing (verified / with unknowns / alternative / no compatible route / not connected) | A, L | engine 26 tests; integration; real T Blok results in [09 §2](09-test-and-performance-report.md) |
| Barrier reports (duplicates, review, stale ≠ resolved, private notes, test label) changing another client's route | A, L | `indoor.test.ts`; FX-01 live run |
| iOS route planner, result, journey preview, manual navigation, reports, report form | A, S | RouteFeatureTests 25/25, APIClientTests 52/52 (7 new), full build; rendered screens (fixture data); **not tapped through in the running app** |
| iOS 360° equirectangular viewer (RealityKit) | A, S | TourFeatureTests 53/53; panorama UI test passes; simulator screenshots confirm orientation (not mirrored) on a labelled TEST PATTERN — no real 360° image exists |
| "View photo" from a route step opens the tour at that stop | A (build), S not tapped | `ExploreTab.swift` + `TourViewerView(tourID:initialNodeID:)`; opening a stop directly is covered by a viewer screenshot |

## 2. Known test issues (not caused by this work, recorded honestly)

- `TourViewerUITests.testTextTourAtAX3` fails "Contrast failed" on "Confirmed by the contributor" in the text tour. Per the UI-redesign session the colour itself passes (inkSecondary 5.70:1 on canvas, tested); the audit flags the text where it scrolls under the iOS 26 top bar at AX3. Open for the founder in [../ui-redesign/08](../ui-redesign/) §3; audit policies were not loosened. The other two viewer UI tests pass.
- Another session's builds on the same simulator terminated some UI-test runs; results above are from clean reruns.

## 3. Data state (dev DB `accesslens` on :5433)

- Migration **0008** applied (additive).
- **T Blok** graph v1 (`01a21f5f-…`): faithful snapshot of 8 active checkpoints and the 2 recorded stairs connections; nothing invented. Routing entrance → classroom 19 says **not connected** until the founder surveys the walkway/door/elevator links ([10 §3](10-demo-and-runbook.md)).
- **FX-01 (Demo fixture)**: 3 fixture checkpoints on a fixture 1st floor, 9 fixture connections with fixture tape widths/step count, fixture door width on E1, graph v1. Shown only where fixtures are visible, always labelled "Demo fixture". One test report was created, confirmed and resolved during the live check (closed).
- A contributor guest account `indoor-session` was created via a one-time invite for the live check; two other single-use invites from this session expire unused on 2026-11-28 23:37.

## 4. Blocked / needs the founder

1. ~~Restart the shared :3310 server~~ — **done** by the integration session (hackathon-8f) at ~03:35 after a green whole-tree typecheck + 264 backend tests; `GET /v1/places/{T Blok}/graph` returns 200 on :3310 (checked 2026-11-28).
2. On site at T Blok with the iPhone 13: survey and record connections + widths (checklist: [../final-release/05-t-blok-field-survey.md](../final-release/05-t-blok-field-survey.md)), then publish v2 with `pnpm graph:publish <placeId>` (dry-run diff by default; commit `560ae6b`) — **no iOS screen publishes a graph version or adds connection measurements yet**; run the route, journey preview, navigation and report flows; record device measurements ([09 §3](09-test-and-performance-report.md)).
3. Approve a push (nothing pushed by this work).
4. Decide report retention (07 §6).

## 5. Commits (local `main`, not pushed)

`8387076` backend · `d341742` docs · `a17fe01` iOS RouteFeature · `6ca188b` 360° viewer + place-page wiring · this docs update.
