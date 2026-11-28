# Live 2.0 — STATUS (source of truth)

> **Superseded for the live Lens by AccessLens 3.0 path first (2026-11-28): see [docs/path-first/STATUS.md](../path-first/STATUS.md).** The Live 2.0 pipeline, consent, cloud endpoint and metrics recorder below are reused; the object-painting overlay, heading-band relevance and HUD were replaced.
>
> **Last updated:** 2026-11-28 (stabilisation pass) · **Physical-device verification: NONE yet.** The iPhone 13 has shown as "unavailable" in `devicectl` all day; every device item below is prepared and waiting for it.

## 1. Implemented (code exists, automated tests pass)

| Area | Where | Tests |
|---|---|---|
| Missed-chair fix: live prompt `live-2026.11-1` + stateless `POST /v1/live/frames` | backend `src/live`, contract `live.ts` | backend 250/250 |
| On-device DETR segmentation, instances with floor contact, **fragment merging** (same label ≤ 2 % apart) | `SpatialKit/Live` | SpatialKit 95 |
| Tracking with expiry; **assessment hysteresis** (state shown after 2 agreeing frames; profile change immediate) | `ObjectTracker`, `Stability.swift` | ✓ |
| **World-space floor points**, smoothed and re-projected to the current camera each frame | `GroundTrackPoints` | ✓ |
| **Fade-out** outline for one frame when an object is missed (never a stale filled mask) | pipeline + overlay | ✓ |
| Clutter rules: "position unclear" drawn only if it could be ahead; doors/people must be nearer (image-only) | `couldBeAhead`, `TraversabilityEngine` | ✓ |
| **Adaptive inference pacing** (camera FPS + thermal + model time), latest frame wins, one in flight | `AdaptiveInferenceRate` | ✓ |
| Compute-unit choice (all / CPU+ANE / CPU+GPU / CPU) and **on-device benchmark** | diagnostics panel | build only |
| **Device metrics recorder** (`Documents/LiveMetrics/*.jsonl`): camera FPS, model ms, e2e ms, tracks, state changes, floor quality, memory, thermal, battery, cloud | `LiveMetricsRecorder` | ✓ (Simulator) |
| Cloud: 12 s client timeout; error → state mapping; backoff; server reliability (slow, 429, 5xx, garbage, budget, concurrency) | controller, `live-reliability.test.ts` | ✓ |
| Small objects on the floor (bottle, cup, book, umbrella…) count as "Object" | `SegmentationLabelMap` | ✓ |
| Licence: Apache-2.0 notice bundled (`THIRD-PARTY-NOTICES.txt`) + "About live detection" sheet | `AccessLens/LiveModels`, `LiveDiagnosticsView.swift` | build |
| Copy: "tap Analyze" removed everywhere; 374 Lens strings all EN+TR | `FindingsTray`, catalog | script check |

## 2. Simulator / Mac verified

- Photo-mode masks on real frames in the app (UI test, iPhone 17e simulator): stairs, chairs. ✓
- Evaluation of the shipping on-device code on 11 labelled real frames (Mac, 05 §2): recall 63 % strict / 79 % lenient, 0 false positives after annotation correction, path relation 13/15. ✓ (small set, see caveats)
- Signed **Demo build for iPhone** succeeds (63 MB app, model 41 MB inside, notice inside). ✓
- Backend restarted on :3310 with `/v1/live/frames` (401 without token = route live). Tunnel registered → :3310; **not reachable from this Mac** (network), reachability from the phone not re-checked.

## 3. Physical-device verified

**Nothing yet.** Requires the iPhone: run `accesslens-app/scripts/live-eval/device-run.sh`, do the checklist in 07 §4, then `pull-metrics.sh`.

## 4. Measured results (with conditions)

| What | Value | Where measured |
|---|---|---|
| DETR model time | ≈ 30 ms (ANE) / 35 ms (all) / 58–62 ms median in the eval run | Mac M4 |
| DeepLabV3 FP16 (rejected fallback) | ≈ 8 ms, but chair 0.5 % vs 4.9 %, no stairs/floor | Mac M4 |
| Gemini live call | 1.36–1.85 s, ≈ $0.0014/call (n = 6) | Mac → Gemini |
| Everything on the iPhone | **not measured** | — |

## 5. Known limitations

See 06. Key ones: 2D masks only; touching/near same-class objects merge; no cables/thresholds/curbs/ramps/handrails on device (cloud only, without outlines); clearance never measured; corridor = camera heading; translation parallax not compensated; in-memory live rate limits (reset on restart, single process); evaluation rules tuned on the same 11 frames.

## 6. Remaining blockers

| Blocker | Needs |
|---|---|
| iPhone 13 not connected | You: connect, unlock, keep Developer Mode on |
| Phone → tunnel reachability not re-checked today | First device run (Safari → `/v1/health`) |
| ngrok local inspector keeps request bodies (P05 finding) | Restart ngrok with `--inspect=false` before demos (not changed here: shared process) |
