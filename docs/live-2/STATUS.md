# Live 2.0 — STATUS (source of truth)

> **Last updated:** 2026-11-28 · Everything below was verified on the Mac and the iOS Simulator. **Nothing has run on an iPhone yet** (the iPhone 13 was not connected).

## Implemented (code + automated tests)

| Area | State | Evidence |
|---|---|---|
| Root cause of the missed chair | Found and fixed (prompt/schema) | 00 §3 — 0 → 4 chairs on 2 real frames |
| Stateless live cloud route + prompt `live-2026.11-1` | Done | backend 244/244, `live-api.test.ts` |
| On-device segmentation (DETR F16P8, Apache-2.0 upstream) | Done, bundled by script | app build includes `.mlmodelc`; Mac ANE ≈ 30 ms |
| Instances, contours with leg gaps, tracking, expiry | Done | SpatialKit 86 tests |
| Rotation-compensated overlay (Core Animation) | Done | projection tests; device alignment **not verified** |
| Traversability + AccessDNA needs + "Assess for…" | Done | traversability tests |
| Automatic scanning, pause/resume, statuses, separate live-cloud opt-in | Done | LensFeature 29 tests |
| Cloud scheduling/fusion (≤1 in flight, gating, backoff, stale drop) | Done | cloud tests |
| Photo-mode masks (Simulator/Tier C) | Done | `LiveLensUITests` on 3 real frames |
| EN/TR strings; consent/safety/camera texts corrected | Done | catalog: additions only + 4 re-keyed sentences |

## In progress / blocked

| Item | State | Needs |
|---|---|---|
| Real-device run (FPS, alignment, raycasts, thermal) | **Blocked** | iPhone 13 connected; then 05 §4 |
| Shared device server on :3310 has no `/v1/live/frames` | Pending | founder restarts it (`pnpm build && pnpm start`) |
| YOLO26n-seg | **Blocked (licence, AGPL)** | founder/legal decision D-L2-03 |
| DETR licence notice in the app/about screen | Pending | founder confirms D-L2-02 |
| `FindingsTray` empty state still says "tap Analyze" | Pending | after the other session commits that file |

## Deferred

LiDAR depth/mesh (phase 06), annotated evaluation set and accuracy metrics (phase 08), DB-backed live usage counters, pre-filling reviewed findings from live tracks, panorama reuse.
