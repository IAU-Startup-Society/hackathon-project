# 05 — Test and performance report

> Everything here was run on 2026-11-28 on the Mac (Apple M4, macOS 26.5.1, Xcode 26.4) and the iOS 26.4 Simulator. **No physical-device run was possible** (iPhone 13 not connected). Device numbers are therefore **not measured**; targets are in 03-roadmap.md.

## 1. Automated tests

| Suite | Command (abridged) | Result |
|---|---|---|
| Backend typecheck | `pnpm typecheck` (accesslens-backend) | ✅ clean |
| Backend all tests | `TEST_DATABASE_URL=…/accesslens_test_live2 pnpm test` | ✅ **244/244** in 24 files (incl. new `test/unit/live.test.ts` 12, `test/integration/live-api.test.ts` 4) |
| Contracts | `pnpm --filter @accesslens/contracts test`, `export:openapi` | ✅ 13/13; OpenAPI regenerated, iOS copy synced |
| SpatialKit | `xcodebuild -scheme AccessLensKit-Package … test -only-testing:SpatialKitTests` | ✅ **86** (new `LiveVisionTests`: labels, instances, leg-gap contours, holes, tracking/expiry/FOV/session, traversability matrix, AccessDNA mapping, heading frame, projection/homography/CA transform, cloud scheduler, fusion) |
| LensFeature | `… -only-testing:LensFeatureTests` | ✅ 29 (new `LiveLensControllerTests` 6: no-AR status, separate live-cloud opt-in, pause/resume, profile/override, wire labels, labelled fake) |
| APIClient | `… -only-testing:APIClientTests` | ✅ 45 (new `LiveMappingTests` 2: generated client multipart + mapping, 429 Retry-After); contract-freshness test passes |
| Domain, Capture, Profile | `… -only-testing:DomainTests …` | ✅ 27 / 13 / 21 (no regressions) |
| App build with model | `xcodebuild -scheme AccessLens build` (Simulator) | ✅ `DETRResnet50SemanticSegmentationF16P8.mlmodelc` compiled into `AccessLens.app` |
| UI: photo-mode masks on real frames | `TEST_RUNNER_LIVE_DEMO_PHOTOS=<frames> xcodebuild … -only-testing:AccessLensUITests/LiveLensUITests` (iPhone 17e) | ✅ chairs-walkway (Chair found), chairs-lab (Chair), stairs (Stairs, "level change ahead"); screenshots kept in the xcresult attachments |

Not run: the full app UI test suite (other sessions own those tests and were using the simulators; two runs here died with simulator "server died"/runner crashes unrelated to assertions and passed on retry on another simulator).

## 2. Detection evidence (real frames, small sample)

**Cloud prompt (Gemini `gemini-3.5-flash-lite`, 6 people-free T Blok frames, old vs new):** chairs reported 0 → 4 (2 frames with chairs); new prompt also reported a floor cable (trip hazard) and thresholds; staircase/handrails kept; no "safe/accessible" claims (enumerated outputs only). Details in 00 §3. n = 6 → **no precision/recall claim**.

**On-device (DETR, 9 real frames on the Mac, visual check of overlays):** chairs segmented with leg gaps in 4/4 chair frames; floor region found in all indoor frames; stairs segmented as `stairs` (17 % of the stairs frame). Misclassifications seen: coat on wall → `bed`/`towel`; corridor wall → `train`; elevator → `refrigerator`. No reference masks were annotated → **no IoU reported**.

**Apple foreground instance masks:** 0 instances on 7/9 frames (rejected, 01 §2.1).

## 3. Latency and cost

| Measure | Value | Conditions |
|---|---|---|
| DETR F16P8 inference | ANE ≈ 30 ms · all ≈ 35 ms · GPU ≈ 80 ms · CPU ≈ 109 ms (warm) | M4 Mac, 1 frame, 3 runs |
| DETR in app, photo mode | ≈ 950–1440 ms incl. extraction | Simulator, Debug, CPU only — **not representative** |
| Gemini live call | 1.36–1.85 s (n = 6) | Mac → Gemini, 1024-px frames, no local detections |
| Gemini cost | ≈ $0.0014 per call (estimate from token usage × price table) | 12 calls = $0.0165 |
| iPhone 13 inference / render FPS / thermal / memory | **not measured** | device not connected |

Cost projection (estimate, not measured): at the scheduler's floor of one call per 3 s, ≈ $0.028 per minute of continuous live cloud use; the default daily cap `AI_DAILY_BUDGET_USD=2` allows ≈ 70 minutes per day across all users.

## 4. Device checklist (to fill on the iPhone 13)

Record build, iOS version, lighting. For each, write the measured value, not the target.

1. Inference rate (`LiveStats.inferencePerSecond`) and `inferenceMs` at nominal thermal; after 5 min.
2. Overlay alignment while panning slowly / quickly (screen recording; misalignment in px at 1 m).
3. Chair placed / moved aside / removed: time until the warning changes and the mask disappears.
4. Floor raycast quality: share of tracks with `measuredPlane` vs `estimatedPlane` vs image-only.
5. Cloud: calls per minute, latency percentiles (`lastCloudLatencyMs`), behaviour offline and on 429.
6. Thermal state after 10 minutes; whether the 12 Hz target must drop (or F16 model needed instead of F16P8).
