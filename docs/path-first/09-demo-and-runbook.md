# 09 — Demo and runbook

## 1. Build and test

| What | Command (from `accesslens-app/`) |
|---|---|
| Fetch the on-device model (once) | `scripts/fetch-live-models.sh` |
| SpatialKit + LensFeature tests only | `cd AccessLensKit && xcodebuild -scheme PathFirst -destination 'platform=iOS Simulator,name=iPhone 17e' -derivedDataPath ../DerivedData/pf -skipPackagePluginValidation test` — `PathFirst` is a local, gitignored scheme (`.swiftpm/xcode/xcshareddata/xcschemes/PathFirst.xcscheme`) building only these targets; on another machine use `-scheme AccessLensKit-Package` |
| Whole package | `cd AccessLensKit && xcodebuild -scheme AccessLensKit-Package -destination 'platform=iOS Simulator,name=iPhone 17e' -derivedDataPath ../DerivedData/pf -skipPackagePluginValidation test` |
| App build | `xcodebuild -project AccessLens.xcodeproj -scheme AccessLens -destination 'platform=iOS Simulator,name=iPhone 17e' -derivedDataPath DerivedData/pf -skipPackagePluginValidation build` |
| Lens UI test | `xcodebuild -project AccessLens.xcodeproj -scheme LensUI -destination 'platform=iOS Simulator,name=AL PathFirst 17e' -derivedDataPath DerivedData/pf -skipPackagePluginValidation test -only-testing:AccessLensUITests/AccessLensUITests/testLensFindingDetailMeasurementAudits` — `LensUI` is a local user scheme (app + UI tests only, gitignored); use your own simulator: several sessions share this Mac |
| Replay on real frames (Mac) | `scripts/path-first/replay.sh <outdir outside the repo> <images…>` |
| Labelled evaluation (Mac) | `scripts/live-eval/run-eval.sh [outdir]` (`AL_MERGE_OVERLAP=0` env reproduces the Live 2.0 merge rule) |
| Backend live tests | `cd ../accesslens-backend && npx vitest run test/unit/live.test.ts test/unit/live-reliability.test.ts` and, with a private DB, `TEST_DATABASE_URL=…/accesslens_test_pf npx vitest run test/integration/live-api.test.ts` |
| Prompt v1 vs v2 (real tokens) | `cd ../accesslens-backend && node --env-file=.env --import @swc-node/register/esm-register src/scripts/live-v2-compare.ts var/eval/live/frames` |

## 2. Install on the iPhone 13

1. Connect and unlock the phone; Developer Mode on; `xcrun devicectl list devices` must show it as **available** (it showed *unavailable* all of 2026-11-28).
2. Backend: the shared device server is `127.0.0.1:3310` behind the ngrok tunnel. It runs the **whole working tree**; restart it only when `pnpm typecheck && pnpm test` pass for the whole tree (several sessions share it). The new prompt needs a server restart to take effect.
3. `scripts/live-eval/device-run.sh` builds the *AccessLens Demo* scheme, installs and launches with `-ALLiveMetrics YES` (metrics recorder on).

## 3. Device checklist (path first) — all **pending**

| # | Scene (controlled, nobody traverses anything) | Expected |
|---|---|---|
| D1 | Empty corridor, phone at chest height and at seated height (~0.9 m) | Dashed line on the floor starting where the floor is first seen; white dotted stop bar where the floor is not seen further; card "Possible passage ahead · Floor seen to about X m" |
| D2 | Lab aisle with chairs/desks at the sides (IMG_7166 scene) | Line along the aisle; **no** warnings for side furniture |
| D3 | Put a chair in the aisle; then move it aside | Within ~1 s red stop bar + chair footprint + card "Something stands in the way…" / "The way ahead is blocked"; after moving it and looking at the spot again, the line extends (not before the spot is seen again) |
| D4 | Two chairs side by side in the aisle | One footprint line; details may say "may be several objects close together" |
| D5 | Glass door, open and closed (IMG_7161–7163 scene) | No amber region; passage stops before the doorway; "Doorway … width and door not checked" |
| D6 | Stairs going down; ramp next to stairs (if available) | Red stop bar "Stairs … not step-free" (wheelchair); with live cloud on, "Ramp candidate on the left/right — slope and width not verified" when Gemini reports one |
| D7 | Turn and walk slowly | Line stays on the floor (world-anchored); hides when tracking is limited |
| D8 | Profile switch Wheelchair → Cane → custom with 60 cm width | Card wording and passage width change at once; observations unchanged |
| D9 | Airplane mode | Lens keeps working; status "Live · on-device only" |
| D10 | 10-minute run with *Show measurements* | Metrics file: camera FPS, model ms p50/p90, end-to-end ms, thermal; pull with `scripts/live-eval/pull-metrics.sh` |

## 4. Demo script (honest)

1. Open Lens → automatic scanning; top bar shows **LIVE · Wheelchair (default)**. Point at the corridor: one dashed line on the floor, "Possible passage ahead — width not verified".
2. Place a chair in the passage (controlled): the line stops before it, red bar, "Something stands in the way at about 2 m". Move it aside, look again: the line extends.
3. Stairs: red bar "Stairs ahead — not step-free". If a real ramp is nearby and live cloud is on: "Ramp candidate on the left — slope and width not verified". Say clearly: the phone model cannot see ramps; the hint comes from the cloud and is unverified.
4. Switch profile to Cane: "Level change ahead" instead of "not step-free".
5. Mapped routing (destination, "no verified route" for T Blok's stairs-only connections): show the indoor-platform session's RouteFeature.
6. Airplane mode: on-device only.

Never say: safe, clear, accessible, verified (for Lens), or "it detects ramps".
