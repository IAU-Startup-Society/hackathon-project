# 05 — Test and performance report

> Updated 2026-11-28 (stabilisation pass). Mac = Apple M4, macOS 26.5.1, Xcode 26.4; Simulator = iOS 26.4. **No physical-device run has happened** (iPhone 13 "unavailable" in `devicectl` throughout). Device numbers are therefore absent, not estimated.

## 1. Automated tests (all passing)

| Suite | Count | Covers (Live 2.0 parts) |
|---|---|---|
| Backend (`pnpm test`, own DB `accesslens_test_live2`) + typecheck | **250** in 25 files | live mapping (6 reference scenes), HTTP route + statelessness, quotas, **reliability**: slow provider → 504 at deadline, 429/5xx → 503 after one retry, garbage → 502, budget exhausted → refused before calling, one call per user (409) |
| SpatialKit | **95** | instances, leg-gap contours, fragment merge, tracking/expiry, traversability matrix, AccessDNA mapping, projection, cloud scheduler/fusion, hysteresis, world-space floor smoothing, frame-rate meter, adaptive pacing, taxonomy remap, clutter rule |
| LensFeature | **32** | controller status/consent/pause/profile, cloud failure → state + backoff, 12 s client timeout, metrics recorder writes valid JSONL without images |
| APIClient / Domain / Capture / Profile / Explore / Place / Tour / DesignSystem | 45 / 27 / 13 / 21 / 23 / 20 / 8 / 6 | no regressions; contract freshness |
| UI (Simulator): `LiveLensUITests` | 3 real frames | real model in photo mode draws masks (stairs, chairs) |
| Builds | — | Simulator app with/without model; **signed Demo build for iPhone** (63 MB, model 41 MB, licence notice bundled) |

## 2. Labelled evaluation of the on-device path (Mac, real frames)

Dataset: `docs/live-2/eval/annotations.json` — 11 real T Blok frames from earlier phone captures (indoor artificial light; 1 outdoor night stairs), **19 scored objects** (15 chairs, 2 staircases, 1 broom, 1 bin), plus optional desks/doors, ignored people, and 7 objects of categories the model cannot recognise. Boxes annotated visually by Claude from grid overlays (approximate; **no pixel masks**). Harness: `accesslens-app/scripts/live-eval/run-eval.sh` (compiles the shipping SpatialKit + Domain sources for macOS).

| Metric | Run 1 (before changes) | Run 2 (after fragment merge + clutter rules; annotation corrected) |
|---|---|---|
| Recall, strict (same class, box IoU ≥ 0.3) | 61 % (11/18) | **63 % (12/19)** |
| Recall, lenient (reference ≥ 50 % covered) | 78 % (14/18) | **79 % (15/19)** |
| Mean box IoU of matched objects | 0.57 | 0.55 |
| False positives (overlap nothing annotated) | 3 (2 would warn) | **0** — but 2 of run 1's 3 were real objects missing from the annotation (added; noted in the file) |
| Path relation vs annotation (in / edge / away) | 12/14 | 13/15 |
| Model time median | 58 ms | 62 ms |

Misses: chairs seen through a glass door (fragmented, f5), a chair covered by a coat (f15), the broom in a corner (f14). Unsupported by the model (needs cloud): 3 raised floor edges/thresholds, 1 cable, 1 handrail, 1 narrow doorway. **Caveats:** 11 frames, one annotator, rules tuned on the same set (no held-out data) → indicative only, not an accuracy claim. Segmentation overlap is box-level only.

## 3. Latency and cost (measured, Mac or cloud)

| Measure | Value | Conditions |
|---|---|---|
| DETR F16P8 | ANE ≈ 30 ms · all ≈ 35 ms · GPU ≈ 80 ms · CPU ≈ 109 ms | M4, warm |
| DeepLabV3 FP16 (fallback candidate) | ≈ 8 ms — **rejected**: chair 0.5 % vs 4.9 % of pixels on the same frame, no floor/stairs classes, stairs frame 100 % "background" | M4 |
| Photo mode in app | ≈ 950–1440 ms | Simulator, Debug, CPU |
| Gemini live call | 1.36–1.85 s; ≈ $0.0014 | Mac → Gemini, n = 6 |

## 4. iPhone 13 measurements — NOT RUN (procedure ready)

1. `accesslens-app/scripts/live-eval/device-run.sh` — builds Demo, installs, launches with `-ALLiveMetrics YES` (recorder on).
2. In Lens: ⋯ → *Show measurements* (live panel), ⋯ → *Benchmark* (compute units on the current frame).
3. Do the scenario list (07 §4), ~10 min total; screen-record for alignment.
4. `accesslens-app/scripts/live-eval/pull-metrics.sh` — copies `Documents/LiveMetrics` and prints: camera FPS, model ms (median/p90), inferences/s, pacing interval, capture→result ms (p50/p90), memory, thermal start/end/worst, battery drop (coarse, 5 % steps), floor-geometry shares, displayed states, state changes, cloud calls/latency/errors.

| Required measurement | Source | Status |
|---|---|---|
| Camera/overlay FPS, late frames | recorder `cameraFPS`, `lateCameraFrames` | pending device |
| On-device latency + rate | `inferenceMs`, `inferencePerSecond`; benchmark | pending |
| End-to-end detection latency | `e2eMsP50/P90` (capture → result applied; +1 display frame) | pending |
| Mask alignment, stability | screen recording + `stateChanges` | pending |
| Tracking stability | `tracksCreated` vs objects present, `stateChanges` | pending |
| False positives / misses | scenario log vs `items` in samples | pending |
| Floor estimation reliability | `ground` shares (measured / estimated / image / none) | pending |
| Memory, thermal, battery | `memoryMB`, `thermal`, `batteryDropSinceStart` | pending |
| Gemini latency and use | `cloudCalls`, `cloudLatencyMsP50/P90`, `cloudErrors`; server log `Live frame analysed … costMicroUsd` | pending |
